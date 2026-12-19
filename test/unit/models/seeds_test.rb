module Masks
  module Server
    require "test_helper"

    class SeedsTest < ActiveSupport::TestCase
      def seed(&block)
        within { Seeds.apply!(&block) }
      end

      setup do
        @ada = create_actor(nickname: "ada")
      end

      test "a client is registered once and updated on the next run" do
        said = seed do
          client "shop-mobile", name: "Shop app", redirect_uris: [ "shop://callback" ], scopes: %i[openid profile orders]
        end

        client = within { Client.find_by!(client_id: "shop-mobile") }
        assert_equal "Shop app", client.name
        assert_equal [ "shop://callback" ], client.redirect_uris
        assert_equal Scopes.join(%w[openid profile orders]), client.allowed_scopes
        assert client.approved?
        assert_match "has the client secret", said.first

        said = seed { client "shop-mobile", name: "Shop", redirect_uris: [ "shop://callback", "shop://other" ] }

        assert_empty said

        within do
          assert_equal "Shop", client.reload.name
          assert_equal [ "shop://callback", "shop://other" ], client.redirect_uris
        end
      end

      test "a client from a preset, a group, and the tenant's settings" do
        seed do
          settings name: "Shop", accent_color: "#3355aa"
          group :staff, name: "Staff", members: [ "ada" ]
          client :grafana, preset: :grafana, url: "https://grafana.example.com", allowed_groups: [ :staff ]
        end

        within do
          assert_equal "Shop", @tenant.reload.name
          assert_equal %w[staff], @ada.reload.group_labels
          grafana = Client.find_by!(client_id: "grafana")
          assert_equal [ "https://grafana.example.com/login/generic_oauth" ], grafana.redirect_uris
          assert_equal %w[staff], grafana.allowed_groups
        end
      end

      test "a tenant block names which tenant is seeded" do
        subdomain = other_tenant.subdomain

        seed do
          tenant subdomain do
            client "wiki", redirect_uris: [ "https://wiki.example.com/cb" ]
          end
        end

        assert within(other_tenant) { Client.exists?(client_id: "wiki") }
        assert_not within { Client.exists?(client_id: "wiki") }
      end

      test "a manager is invited with the manage scope, and the link is printed once" do
        said = seed { manager "grace@example.com" }

        grace = within { Actor.locate("grace@example.com") }
        assert_equal "grace", grace.nickname
        assert grace.owns?
        assert_not grace.activated?
        assert_equal 1, said.size
        assert_match %r{grace@example.com sets a password at /invite/\S+ within 1 week}, said.first

        said = seed { manager "grace@example.com", nickname: "grace" }

        assert_match "grace@example.com holds an invitation until", said.first
        assert_equal 1, within { Invitation.where(actor_id: grace.id).count }
      end

      test "a manager who already has an account gains the manage scope and no link" do
        within { @ada.update!(email: "ada@example.com") }

        said = seed { manager "ada@example.com" }

        assert_empty said
        assert within { @ada.reload.owns? }
        assert within { @ada.activated? }
      end

      test "a seeded password and authenticator app let the manager sign in at once" do
        secret = ROTP::Base32.random

        said = seed { manager "grace@example.com", password: "a-seeded-password", otp_secret: secret }

        assert_equal [ "#{@tenant.subdomain}: grace@example.com signs in with the seeded password and the seeded authenticator app." ], said

        within do
          grace = Actor.locate("grace@example.com")
          assert grace.activated?
          assert grace.otp?
          assert grace.email_verified_at.present?
          assert_equal grace, Actor.authenticate("grace", "a-seeded-password")
          assert grace.verify_otp(ROTP::TOTP.new(secret).now)
          assert_nil @tenant.reload.setup_token
        end
        assert @tenant.set_up?
      end

      test "a seeded password is the first password only, and a later run leaves it alone" do
        seed { manager "grace@example.com", password: "the-first-password" }
        said = seed { manager "grace@example.com", password: "another-password" }

        assert_empty said
        within { assert_equal "grace", Actor.authenticate("grace", "the-first-password")&.nickname }
      end

      test "password_env and otp_secret_env read the variables they name, and stop when one is empty" do
        ENV.update("SEED_PASSWORD" => "a-seeded-password", "SEED_OTP" => ROTP::Base32.random)

        seed { manager "grace@example.com", password_env: "SEED_PASSWORD", otp_secret_env: "SEED_OTP" }

        within { assert Actor.locate("grace@example.com").otp? }

        error = assert_raises(Declared::Invalid) { seed { manager "hal@example.com", password_env: "SEED_MISSING" } }
        assert_match "SEED_MISSING holds no password for hal@example.com", error.message
      ensure
        ENV.delete("SEED_PASSWORD")
        ENV.delete("SEED_OTP")
      end

      test "a password the sign-in policy refuses stops the seed" do
        error = assert_raises(Declared::Invalid) { seed { manager "grace@example.com", password: "short" } }

        assert_match "refuses the seeded password (short-password)", error.message
      end

      test "in production a seeded password needs the public address, since no setup screen keeps one" do
        with_masks_config(pin_origin: true) do
          error = assert_raises(Declared::Invalid) { seed { manager "grace@example.com", password: "a-seeded-password" } }
          assert_match "config.masks.public_origin_template", error.message

          with_masks_config(public_origin_template: "https://auth.example.test") do
            seed { manager "grace@example.com", password: "a-seeded-password" }
          end
        end

        within { assert Actor.locate("grace@example.com").activated? }
      end

      test "an actor is seeded with a password and scopes, and a later run leaves the password alone" do
        said = seed { actor "sam", email: "sam@example.com", password: "a-seeded-password", scopes: %w[orders] }

        assert_equal [ "#{@tenant.subdomain}: sam@example.com signs in with the seeded password." ], said

        within do
          sam = Actor.locate("sam")
          assert_equal "sam@example.com", sam.email
          assert sam.holds?("orders")
          assert_not sam.manages?
          assert_equal sam, Actor.authenticate("sam", "a-seeded-password")
        end

        assert_empty seed { actor "sam", password: "another-password" }
        within { assert_equal "sam", Actor.authenticate("sam", "a-seeded-password")&.nickname }
      end

      test "the tenant's security settings are seeded, and an environment pin refuses the seed" do
        seed do
          settings pkce_required: true, browsers_only: true, suspend_after: 90, delete_after: 180,
                   risky_networks: [ "10.0.0.0/8", "203.0.113.7" ], dynamic_client_scopes: %w[openid profile],
                   signing_algorithm: "ES384", key_rotation_days: 30
        end

        @tenant.reload
        assert @tenant.pkce_required
        assert @tenant.browsers_only
        assert_equal 90, @tenant.suspend_after
        assert_equal 180, @tenant.delete_after
        assert_equal "10.0.0.0/8\n203.0.113.7", @tenant.risky_networks
        assert_equal "openid profile", @tenant.dynamic_client_scopes
        assert_equal "ES384", @tenant.signing_algorithm
        assert_equal 30, @tenant.key_rotation_days

        seed { settings suspend_after: 0 }
        assert_nil @tenant.reload.suspend_after

        error = assert_raises(Declared::Invalid) { seed { settings risky_networks: "not-a-network" } }
        assert_match "not-a-network", error.message

        error = assert_raises(Declared::Invalid) { seed { settings dynamic_client_scopes: %w[openid masks:manage] } }
        assert_match "masks:manage", error.message

        error = with_masks_config(browsers_only: true) { assert_raises(Declared::Invalid) { seed { settings browsers_only: false } } }
        assert_match "MASKS_BROWSERS_ONLY pins", error.message
      end

      test "a captcha is seeded with its secret from a variable, and nil removes it" do
        ENV.update("SEED_CAPTCHA" => "turnstile-secret")

        seed { captcha "turnstile", site_key: "1x00000000000000000000AA", secret_env: "SEED_CAPTCHA" }

        within do
          @tenant.reload
          assert_equal "turnstile", @tenant.captcha_service
          assert_equal "1x00000000000000000000AA", @tenant.captcha_site_key
          assert_equal "turnstile-secret", @tenant.captcha_secret
        end

        seed { captcha "turnstile", site_key: "2x00000000000000000000AB" }

        within do
          assert_equal "turnstile-secret", @tenant.reload.captcha_secret
          assert_equal "2x00000000000000000000AB", @tenant.captcha_site_key
        end

        error = assert_raises(Declared::Invalid) { seed { captcha "abacus", site_key: "x", secret: "y" } }
        assert_match "abacus", error.message

        seed { @document["captcha"] = nil }
        assert_nil @tenant.reload.captcha_service
      ensure
        ENV.delete("SEED_CAPTCHA")
      end

      test "an organization, a profile field, an LDAP credential, and an event stream are seeded" do
        seed do
          organization "acme", name: "Acme", roles: [ "auditor" ]
          field "badge", name: "Badge", multiple: true
          ldap_credential "nas", secret: "the-password-of-the-nas"
          event_stream "siem", url: "https://siem.example/in", organization: "acme"
        end

        within do
          assert_equal [ "auditor" ], Organization.find_by!(key: "acme").roles
          assert_predicate ProfileField.find_by!(key: "badge"), :multiple
          assert LdapCredential.named("nas")
          assert_equal "acme", EventStream.find_by!(key: "siem").organization.key
        end
      end

      test "a logo, a mail template, a sender, and a provider are seeded" do
        require "vips"
        ENV.update("SEED_SMTP_PASSWORD" => "smtp-secret", "SEED_GITHUB_SECRET" => "github-secret")
        logo = ::Rails.root.join("tmp/seed-logo.png")
        logo.binwrite(Vips::Image.black(40, 40).pngsave_buffer)

        seed do
          logo "tmp/seed-logo.png"
          mail_template "invitation", subject: "Join {{tenant}}"
          sender "smtp", service: "smtp", name: "Office mail",
                 config: { address: "smtp.example.com", from: "shop@example.com", username: "shop", password_env: "SEED_SMTP_PASSWORD" }
          provider "github", preset: "github", client_id: "gh-client", client_secret_env: "SEED_GITHUB_SECRET",
                   email_domains: [ "example.com" ]
          provider "corp", name: "Corp", protocol: "oauth2", client_id: "corp", client_secret: "corp-secret",
                   authorization_url: "https://corp.example.com/authorize", token_url: "https://corp.example.com/token",
                   userinfo_url: "https://corp.example.com/me", scopes: %w[openid email]
        end

        within do
          assert TenantLogo.exists?(tenant_id: @tenant.id)
          assert_equal "Join {{tenant}}", MailTemplate.for("invitation").subject

          sender = Sender.find_by!(key: "smtp")
          assert_equal "Office mail", sender.name
          assert_equal "smtp.example.com", sender.settings["address"]
          assert_includes sender.secrets_held, "password"
          assert sender.primary

          github = Provider.find_by!(key: "github")
          assert_equal "gh-client", github.client_id
          assert_equal "github-secret", github.client_secret
          assert_equal "example.com", github.email_domains
          assert_equal "https://github.com/login/oauth/authorize", github.authorization_url

          corp = Provider.find_by!(key: "corp")
          assert_equal "email openid", corp.scopes
          assert_equal "https://corp.example.com/me", corp.userinfo_url
        end

        error = assert_raises(Declared::Invalid) { seed { provider "nope", preset: "nowhere" } }
        assert_match "nowhere", error.message

        error = assert_raises(Declared::Invalid) { seed { sender "smtp", service: "mailgun" } }
        assert_match "keeps its service", error.message
      ensure
        ENV.delete("SEED_SMTP_PASSWORD")
        ENV.delete("SEED_GITHUB_SECRET")
        logo&.delete if logo&.exist?
      end

      test "a policy entry creates the tenant's default policy and opens signup" do
        seed { policy signup: true, email: "required" }

        within do
          policy = @tenant.reload.sign_in_policy
          assert_equal "default", policy.key
          assert policy.signup
          assert_equal SignInPolicy::REQUIRED, policy.email
        end

        seed { policy signup: false }

        within { assert_not @tenant.reload.sign_in_policy.signup }
        assert_equal 1, within { SignInPolicy.count }
      end

      test "a named policy is seeded, a client takes it, and a client cannot name one the seed does not" do
        seed do
          policy "staff", second_factor_required: true, password_minimum: 16
          client "back-office", redirect_uris: [ "https://office.example.com/callback" ], sign_in_policy: "staff"
        end

        within do
          staff = SignInPolicy.find_by!(key: "staff")
          assert_equal "Staff", staff.name
          assert staff.second_factor_required
          assert_equal 16, staff.password_minimum
          assert_equal staff, Client.find_by!(client_id: "back-office").sign_in_policy
        end

        seed { client "back-office", redirect_uris: [ "https://office.example.com/callback" ], sign_in_policy: nil }
        within { assert_nil Client.find_by!(client_id: "back-office").sign_in_policy }

        error = assert_raises(Declared::Invalid) do
          seed { client "back-office", redirect_uris: [ "https://office.example.com/callback" ], sign_in_policy: "contractors" }
        end
        assert_match "contractors", error.message
      end

      test "a client takes every setting /manage does, and a public one stays public" do
        seed do
          client "spa", redirect_uris: [ "https://spa.example.com/callback" ], token_endpoint_auth_method: "none",
                 grant_types: %w[authorization_code refresh_token], post_logout_redirect_uris: [ "https://spa.example.com/" ],
                 required_scopes: %w[openid], dpop_bound_access_tokens: true, consent_required: true, consent_lifetime: 86_400,
                 logo_uri: "https://spa.example.com/logo.png", resources: [ "https://api.example.com" ],
                 require_pushed_authorization_requests: true, app_passwords: true
        end

        within do
          spa = Client.find_by!(client_id: "spa")
          assert spa.public?
          assert_nil spa.secret_digest
          assert_equal [ "https://spa.example.com/" ], spa.post_logout_redirect_uris
          assert_equal "openid", spa.required_scopes
          assert spa.dpop_bound_access_tokens
          assert spa.consent_required
          assert_equal 86_400, spa.consent_lifetime
          assert_equal [ "https://api.example.com" ], spa.resources
          assert spa.require_pushed_authorization_requests
          assert spa.app_passwords
          assert_equal "https://spa.example.com/logo.png", spa.logo_uri
        end

        seed { client "spa", redirect_uris: [ "https://spa.example.com/callback" ], token_endpoint_auth_method: "none", consent_lifetime: 0 }
        within { assert_nil Client.find_by!(client_id: "spa").consent_lifetime }

        error = assert_raises(Declared::Invalid) do
          seed { client "spa", redirect_uris: [ "https://spa.example.com/callback" ], token_endpoint_auth_method: "client_secret_basic" }
        end
        assert_match "stays public", error.message

        error = assert_raises(Declared::Invalid) { seed { client "spa", redirect_uris: [ "x" ], shade: "red" } }
        assert_match "shade", error.message
      end

      test "an app moved to a signed key lets go of its old secret" do
        address = { redirect_uris: [ "https://office.example.com/callback" ] }
        seed { client "back-office", **address, client_secret: "the-first-secret-of-the-office" }
        within { assert Client.find_by!(client_id: "back-office").authenticate_secret("the-first-secret-of-the-office") }

        key = JWT::JWK.new(OpenSSL::PKey::EC.generate("prime256v1")).export.transform_keys(&:to_s)
        seed { client "back-office", **address, token_endpoint_auth_method: "private_key_jwt", jwks: { "keys" => [ key ] } }

        within do
          office = Client.find_by!(client_id: "back-office")
          assert_nil office.secret_digest
          assert_nil office.secret_check
        end
      end

      test "a policy key masks does not read stops the seed" do
        error = assert_raises(Declared::Invalid) { seed { policy shade: "red" } }

        assert_match "shade", error.message
      end

      test "with manage off, a tenant is set up as soon as it exists" do
        with_masks_config(manage: false) do
          subdomain = "fresh-#{SecureRandom.hex(4)}"
          with_masks_config(tenant: subdomain) { Seeds.apply! { settings name: "Fresh" } }

          assert Tenant.active.find_by!(subdomain: subdomain).set_up?
        end
      end

      test "a manager's nickname comes from the address unless the seed names one" do
        seed do
          manager "first.last+shop@example.com"
          manager "ops@example.com", nickname: "operations"
        end

        within do
          assert_equal "first.lastshop", Actor.locate("first.last+shop@example.com").nickname
          assert_equal "operations", Actor.locate("ops@example.com").nickname
        end
      end

      test "the declared tenant is created when it is missing, and seeded" do
        subdomain = "fresh-#{SecureRandom.hex(4)}"

        said = with_masks_config(tenant: subdomain) { Seeds.apply! { manager "grace@example.com" } }

        fresh = Tenant.active.find_by!(subdomain: subdomain)
        assert_match "#{subdomain}: grace@example.com sets a password", said.first
        assert within(fresh) { Actor.locate("grace@example.com").owns? }
        assert_not fresh.set_up?
      end

      test "a setting masks does not read stops the seed" do
        error = assert_raises(Declared::Invalid) { seed { client "wiki", shade: "red" } }

        assert_match "shade", error.message
      end
    end
  end
end
