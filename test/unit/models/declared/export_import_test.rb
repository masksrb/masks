module Masks
  module Server
    require "test_helper"
    require "vips"

    class DeclaredExportImportTest < ActiveSupport::TestCase
      KEY = OpenSSL::PKey::EC.generate("prime256v1").to_pem
      PROVIDER = { "protocol" => "oauth2", "client_id" => "x", "client_secret" => "provider-secret", "authorization_url" => "https://up.example/a",
                   "token_url" => "https://up.example/t", "userinfo_url" => "https://up.example/u" }.freeze

      WHOLE = {
        "name" => "Acme", "accent_color" => "#112233", "background_color" => "#445566", "key_rotation_days" => 30, "suspend_after" => 90, "pkce_required" => false,
        "ldap_enabled" => true, "ldap_posix" => true, "risky_networks" => %w[10.0.0.0/8 192.0.2.0/24],
        "dynamic_client_scopes" => %w[email openid], "invitation_lifetime" => 7200,
        "captcha" => { "service" => "turnstile", "site_key" => "site", "secret" => "captcha-secret" },
        "policies" => {
          "strict" => { "name" => "Strict", "password_minimum" => 14, "providers" => [ "up" ], "refuse_compromised_passkeys" => true, "session_lifetime" => 3600 },
          "open" => { "signup" => true, "signup_scopes" => "openid email" }
        },
        "sign_in_policy" => "strict",
        "mail_templates" => { "approved" => { "subject" => "Come in", "message" => "Hello {{ name }}" } },
        "senders" => { "post" => { "service" => "smtp", "config" => { "from" => "a@example.com", "address" => "smtp.example.com", "password" => "smtp-secret" } } },
        "organizations" => { "partner" => { "name" => "Partner", "roles" => [ "auditor" ], "sign_in_policy" => "open" } },
        "providers" => {
          "up" => PROVIDER.merge("organization" => "partner", "role_claim" => "teams", "role_map" => { "ops" => "auditor" }, "scopes" => %w[read email],
                                 "claims" => { "email" => "mail" }),
          "apple" => PROVIDER.except("client_secret").merge("token_auth_method" => "signed_secret", "team_id" => "T", "key_id" => "K", "private_key" => KEY)
        },
        "domains" => { "acme.example" => { "provider" => "apple" } },
        "fields" => { "badge" => { "name" => "Badge", "multiple" => true, "self_service" => true } },
        "groups" => {
          "staff" => { "name" => "Staff", "gid_number" => 2001 },
          "all" => { "source" => "group", "parent_labels" => %w[staff partner:auditor] },
          "local" => { "source" => "rule", "rule" => [ { "kind" => "email_domain", "value" => "example.com" } ] },
          "ops" => { "source" => "provider", "provider" => "apple", "upstream_group" => "ops" }
        },
        "apps" => {
          "wiki" => { "name" => "Wiki", "url" => "https://wiki.example", "redirect_uris" => [ "https://wiki.example/cb" ], "client_secret" => "wiki-client-secret-value",
                      "allowed_groups" => %w[staff], "sign_in_policy" => "strict", "released_fields" => { "badges" => "badge" },
                      "access_token_lifetime" => 600, "consent_required" => true, "required_scopes" => [ "openid" ] },
          "spa" => { "redirect_uris" => [ "https://spa.example/cb" ], "token_endpoint_auth_method" => "none", "dpop_bound_access_tokens" => true },
          "deploy" => { "grant_types" => [ "client_credentials" ], "manage_roles" => [ ManageRoles::READ ] },
          "proxy" => { "preset" => "proxy", "url" => "https://old.example", "forward_auth_rules" => [] }
        },
        "ldap_credentials" => { "nas" => { "app" => "wiki", "secret" => "the-password-of-the-nas" } },
        "event_streams" => { "siem" => { "url" => "https://siem.example/in", "actions" => [ "login.refused" ], "organization" => "partner",
                                         "secret" => "a-long-enough-signing-secret" } }
      }.freeze
      SECRETS = [ "provider-secret", "captcha-secret", "smtp-secret", "a-long-enough-signing-secret", "PRIVATE KEY", "$2a$", "wiki-client-secret" ].freeze

      setup do
        quietly { within { Declared.new({ "tenants" => { @tenant.subdomain => WHOLE } }).apply! } }
      end

      def quietly
        was = DomainClaim.method(:txt_records)
        DomainClaim.define_singleton_method(:txt_records) { |_name| [] }
        yield
      ensure
        DomainClaim.define_singleton_method(:txt_records, was)
      end

      def export(tenant = @tenant, secrets: true)
        Declared::Export.new(Tenant.find(tenant.id), secrets: secrets).to_yaml
      end

      def import(text, tenant = other_tenant, by: nil)
        Declared::Import.uploaded(tenant, StringIO.new(text), by: by)
      end

      def refused(text)
        assert_raises(Declared::Invalid) { import(text).apply! }.message
      end

      def without_ldap(text)
        YAML.safe_load(text).except("ldap_credentials").to_yaml(line_width: -1)
      end

      test "export, import into an empty tenant, and export again gives the same file" do
        first = export
        within { LdapCredential.named("nas").delete }

        result = import(first).apply!

        assert_equal first, export(other_tenant)
        assert_empty result.missing
        within(other_tenant) do
          assert Client.find_by!(client_id: "wiki").authenticate_secret("wiki-client-secret-value")
          assert LdapCredential.check("nas", "the-password-of-the-nas")
          assert_equal "a-long-enough-signing-secret", EventStream.find_by!(key: "siem").secret
        end
      end

      test "a logo comes through unchanged" do
        within { TenantLogo.store!(@tenant, ::Vips::Image.gaussnoise(300, 300).cast(:uchar).pngsave_buffer) }
        @tenant.reload
        import(without_ldap(export)).apply!

        assert_equal @tenant.logo_digest, other_tenant.reload.logo_digest
      end

      test "importing a tenant's own file again changes nothing" do
        result = import(export, @tenant).preview

        assert_empty result.changes
        assert_empty result.missing
      end

      test "a file without secrets holds none, names each one, and the import reports what is missing" do
        text = export(secrets: false)
        SECRETS.each { |secret| refute_includes text, secret }

        result = import(text).apply!
        names = result.missing.map(&:variable)

        %w[TENANT_PROVIDER_UP_CLIENT_SECRET TENANT_PROVIDER_APPLE_PRIVATE_KEY TENANT_CAPTCHA_SECRET TENANT_SENDER_POST_PASSWORD
           TENANT_APP_WIKI_CLIENT_SECRET TENANT_LDAP_NAS_SECRET TENANT_STREAM_SIEM_SECRET].each { |name| assert_includes names, name }
        assert_equal names.sort, text.scan(/_env: (\S+)/).flatten.sort
        assert_nil within(other_tenant) { LdapCredential.named("nas") }
        refute_equal "unfilled", within(other_tenant) { EventStream.find_by!(key: "siem").secret }
      end

      test "a captcha with no secret stays off, so nobody has to pass one that cannot be passed" do
        text = { "captcha" => { "service" => "turnstile", "site_key" => "site", "secret_env" => "X" } }.to_yaml
        result = Declared::Import.uploaded(other_tenant, StringIO.new(text), by: nil).apply!

        assert_equal [ "the captcha: secret" ], result.missing.map(&:to_s)
        assert_nil other_tenant.reload.captcha_service
      end

      test "a file without secrets keeps the secrets a tenant already holds" do
        before = export
        result = import(export(secrets: false), @tenant).apply!

        assert_empty result.missing
        assert_equal before, export
      end

      test "an operator fills the secrets from the environment" do
        ENV.store "TENANT_PROVIDER_UP_CLIENT_SECRET", "from-the-operator"
        result = Declared::Import.from_operator(other_tenant, export(secrets: false)).apply!

        refute_includes result.missing.map(&:variable), "TENANT_PROVIDER_UP_CLIENT_SECRET"
        assert_equal "from-the-operator", within(other_tenant) { Provider.find_by!(key: "up").client_secret }
      ensure
        ENV.delete("TENANT_PROVIDER_UP_CLIENT_SECRET")
      end

      test "an uploaded file never reads a server variable" do
        ENV.store "MASKS_PROBE", "server-side-value-of-a-variable"
        text = { "event_streams" => { "x" => { "url" => "https://x.example/in", "secret_env" => "MASKS_PROBE" } } }.to_yaml
        result = import(text).apply!

        refute_equal "server-side-value-of-a-variable", within(other_tenant) { EventStream.find_by!(key: "x").secret }
        refute_includes result.to_h.to_s, "server-side-value-of-a-variable"
        assert_equal [ "MASKS_PROBE" ], result.missing.map(&:variable)
      ensure
        ENV.delete("MASKS_PROBE")
      end

      test "an uploaded file reaches no other tenant, limit, path, or credential" do
        assert_match "names tenants", refused({ "tenants" => { @tenant.subdomain => { "name" => "Taken" } } }.to_yaml)
        assert_match "names limits", refused({ "limits" => { "attempt" => 1 } }.to_yaml)
        assert_match "prune works only", refused({ "prune" => true, "apps" => {} }.to_yaml)
        assert_match "never a path", refused({ "logo" => "/etc/passwd" }.to_yaml)
        assert_match "holds no password", refused({ "managers" => { "a@example.com" => { "password" => "x" * 20 } } }.to_yaml)
        assert_match "holds no password", refused({ "actors" => { "a" => { "password_env" => "HOME" } } }.to_yaml)
        assert_match "makes the verification value", refused({ "domains" => { "a.example" => { "verification" => "a" * 40 } } }.to_yaml)
        assert_match "manage console", refused({ "apps" => { Client::CONSOLE_ID => {} } }.to_yaml)
        refute_equal "Taken", @tenant.reload.name
      end

      test "a file masks cannot read is refused without repeating it" do
        assert_match "empty", refused("{}")
        assert_match "mapping", refused("just words")
        assert_match "not YAML", refused("a: &x [1]\nb: *x")
        assert_match "not YAML", refused("secret: 'unclosed-secret")
        assert_match "larger", refused("a" * (Declared::Import::LIMIT + 1))
        assert_match "cannot use", refused({ "suspend_after" => [ 1 ] }.to_yaml)
      end

      test "an LDAP password another tenant on the server uses is left out and reported" do
        result = import(export).apply!

        assert_equal [ "LDAP credential nas" ], result.missing.map(&:where)
        assert_nil within(other_tenant) { LdapCredential.named("nas") }
        assert within { LdapCredential.check("nas", "the-password-of-the-nas") }
      end

      test "a preview lists what would change and changes nothing" do
        before = export(other_tenant)
        counted = -> { within(other_tenant) { [ Event.count, Actor.count, Client.count, LdapCredential.count, TenantLogo.count ] } }

        was = counted.call
        result = import(export(secrets: false)).preview

        assert_equal before, export(other_tenant)
        assert_equal was, counted.call
        assert result.changes.any? { |change| change.section == "apps" && change.key == "wiki" && change.added }
        assert_includes result.changes.find { |change| change.section == "tenant" }.settings, "accent_color"
        refute result.messages.any? { |line| line.include?("client secret ") && line.include?("shown again") }
      end

      test "a preview names the settings that change and the permissions an account gains" do
        ada = create_actor(nickname: "ada", email: "ada@example.com", scopes: "openid")
        result = import({ "apps" => { "wiki" => { "redirect_uris" => [ "https://new.example/cb" ] } }, "actors" => { "ada" => { "scopes" => [ "masks:manage" ] } } }.to_yaml, @tenant).preview

        assert_includes result.changes.find { |change| change.key == "wiki" }.settings, "redirect_uris"
        assert_match "ada@example.com gets the permissions masks:manage", result.messages.join
        refute within { ada.reload.manages? }
      end

      test "an export leaves out accounts, the console, apps that registered themselves, and signing keys" do
        create_actor(nickname: "grace-the-person")
        within { Client.console!(Issuer.new(@tenant, "https://id.example")) }
        create_client(name: "Self registered", dynamic: true)
        text = export

        [ "grace-the-person", Client::CONSOLE_ID, "Self registered", "BEGIN RSA", within { @tenant.signing_key.kid } ].each { |held| refute_includes text, held }
      end

      test "an import is recorded, and names who did it" do
        owner = create_actor(other_tenant, nickname: "owner", scopes: "openid #{Scopes::MANAGE}")
        import(without_ldap(export), by: owner).apply!

        event = within(other_tenant) { Event.find_by!(action: Event::TENANT_IMPORTED) }
        assert_equal owner.id, event.by_id
        assert_equal owner.id, within(other_tenant) { Event.where(action: Event::CLIENT_CREATED).last.by_id }
      end
    end
  end
end
