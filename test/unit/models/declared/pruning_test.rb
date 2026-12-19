module Masks
  module Server
    require "test_helper"

    class DeclaredPruningTest < ActiveSupport::TestCase
      WIKI = { "redirect_uris" => [ "https://wiki.example/cb" ] }.freeze
      EVERYTHING = {
        "fields" => { "badge" => {}, "team" => {} },
        "policies" => { "strict" => {}, "loose" => {} },
        "mail_templates" => { "approved" => { "subject" => "In" } },
        "senders" => { "post" => { "service" => "smtp", "config" => { "from" => "a@example.com", "address" => "smtp.example.com" } } },
        "organizations" => { "acme" => {} },
        "providers" => { "up" => { "protocol" => "oauth2", "client_id" => "x", "client_secret" => "s", "authorization_url" => "https://up.example/a",
                                   "token_url" => "https://up.example/t", "userinfo_url" => "https://up.example/u" } },
        "groups" => { "staff" => { "members" => [ "ada" ] } },
        "apps" => { "wiki" => WIKI, "chat" => WIKI },
        "ldap_credentials" => { "nas" => {} },
        "event_streams" => { "siem" => { "url" => "https://siem.example/in" } }
      }.freeze
      NOTHING = EVERYTHING.transform_values { {} }.merge("prune" => true).freeze

      setup do
        @ada = create_actor(nickname: "ada", scopes: "openid #{Scopes::MANAGE}")
        apply(EVERYTHING)
        within do
          DomainClaim.create!(domain: "acme.example")
          @ada.update!(profile_values: { "badge" => "north" })
        end
      end

      def apply(document)
        within { Declared.new({ "tenants" => { @tenant.subdomain => document } }).apply! }
      end

      def standing
        within do
          [ Client, Provider, Sender, EventStream, Organization, SignInPolicy ].to_h { |model| [ model.name.demodulize, model.active.pluck(:id).sort ] }
            .merge("Group" => Group.ids.sort, "Field" => ProfileField.pluck(:key).sort, "Domain" => DomainClaim.ids,
                   "Ldap" => LdapCredential.live.ids, "Mail" => MailTemplate.ids, "Actor" => Actor.ids)
        end
      end

      test "a section with nothing in it prunes nothing" do
        before = standing

        apply(EVERYTHING.transform_values { nil }.merge("prune" => true))

        assert_equal before, standing
      end

      test "pruning archives what has an archive, removes the rest, and says each thing it did" do
        said = apply(NOTHING.merge("domains" => {})).join("\n")

        within do
          assert Client.find_by!(client_id: "wiki").archived?
          assert Provider.find_by!(key: "up").archived?
          sender = Sender.find_by!(key: "post")
          assert sender.archived?
          refute sender.primary
          assert EventStream.find_by!(key: "siem").archived?
          assert Organization.find_by!(key: "acme").archived?
          assert SignInPolicy.find_by!(key: "strict").archived?
          assert_empty LdapCredential.live
          assert_equal [ 0, 0, 0 ], [ Group.count, MailTemplate.count, DomainClaim.count ]
          assert_equal [ "badge" ], ProfileField.pluck(:key)
          assert_equal({ "badge" => "north" }, @ada.reload.profile_values)
        end

        [ "app wiki is archived", "group staff is deleted", "LDAP credential nas is revoked", "the field badge", "domain acme.example is released" ].each do |line|
          assert_match line, said
        end
      end

      test "without prune, a file archives nothing" do
        assert_no_changes(-> { standing }) { apply(NOTHING.except("prune")) }
      end

      test "a section the file leaves out, an empty file, and a file that only says prune remove nothing" do
        assert_no_changes -> { standing } do
          apply({})
          within { Declared.new({}).apply! }
          apply("prune" => true)
          apply("prune" => true, "apps" => EVERYTHING["apps"])
        end
      end

      test "pruning keeps the console, apps masks registered itself, accounts, and managers" do
        kept = within do
          [
            Client.console!(Issuer.new(@tenant, "https://id.example")),
            create_client(dynamic: true),
            create_client(client_id: "https://app.example/client", metadata_expires_at: 1.day.from_now),
            create_client(approved_at: Time.current, handshake_return_to: "https://app.example/back")
          ]
        end
        machine = create_client(enrolled_by: kept.last)

        apply(NOTHING.merge("managers" => {}, "actors" => {}))

        within do
          assert((kept + [ machine ]).none? { |client| client.reload.archived? })
          assert @ada.reload.manages?
        end
      end

      test "pruning keeps the tenant's default policy and a policy something still uses" do
        apply("sign_in_policy" => "strict", "apps" => { "wiki" => WIKI.merge("sign_in_policy" => "loose") })
        said = apply("prune" => true, "policies" => {}).join("\n")

        within { assert_equal %w[loose strict], SignInPolicy.active.order(:key).pluck(:key) }
        assert_match "strict, and it stays because it is the tenant's default", said
        assert_match "loose, and it stays because an app", said
      end

      test "pruning keeps the domain sign-in is served from" do
        within { DomainClaim.find_by!(domain: "acme.example").update!(verified_at: Time.current) }
        @tenant.reload.tap { |held| within { held.update!(custom_host: "login.acme.example") } }

        assert_match "sign-in is served from login.acme.example", apply("prune" => true, "domains" => {}).join
        assert within { DomainClaim.exists?(domain: "acme.example") }
      end

      test "an archived app the file names again comes back when the file prunes" do
        apply("prune" => true, "apps" => { "chat" => WIKI })
        assert within { Client.find_by!(client_id: "wiki").archived? }

        apply("prune" => true, "apps" => EVERYTHING["apps"])
        refute within { Client.find_by!(client_id: "wiki").archived? }
      end

      test "pruning never reaches another tenant" do
        kept = create_client(other_tenant, approved_at: Time.current)
        apply(NOTHING)

        refute within(other_tenant) { kept.reload.archived? }
      end
    end
  end
end
