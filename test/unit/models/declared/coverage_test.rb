module Masks
  module Server
    require "test_helper"

    class DeclaredCoverageTest < ActiveSupport::TestCase
      WIKI = { "redirect_uris" => [ "https://wiki.example/cb" ] }.freeze

      setup do
        @ada = create_actor(nickname: "ada", scopes: "openid #{Scopes::MANAGE}")
      end

      def apply(document)
        within { Declared.new({ "tenants" => { @tenant.subdomain => document } }).apply! }
      end

      def refused(document)
        assert_raises(Declared::Invalid) { apply(document) }.message
      end

      def answering_dns(values)
        was = DomainClaim.method(:txt_records)
        DomainClaim.define_singleton_method(:txt_records) { |_name| values }
        yield
      ensure
        DomainClaim.define_singleton_method(:txt_records, was)
      end

      def with_env(values)
        was = values.keys.index_with { |name| ENV[name] }
        ENV.update(values)
        yield
      ensure
        ENV.update(was)
      end

      test "a domain is claimed, told what to publish, and proven once the record is there" do
        token = "a" * 40
        document = { "domains" => { "acme.example" => { "verification" => token } }, "custom_host" => "login.acme.example" }

        answering_dns([]) do
          said = apply(document).join("\n")
          assert_match "masks-verification=#{token}", said
          assert_match "not served from login.acme.example yet", said
        end
        assert_nil @tenant.reload.custom_host

        answering_dns([ "masks-verification=#{token}" ]) { apply(document) }

        assert within { DomainClaim.find_by!(domain: "acme.example").verified? }
        assert_equal "login.acme.example", @tenant.reload.custom_host
        assert_empty apply(document)
      end

      test "a domain sends people to a provider the file declares" do
        provider = { "protocol" => "oauth2", "client_id" => "x", "client_secret" => "s", "authorization_url" => "https://up.example/a",
                     "token_url" => "https://up.example/t", "userinfo_url" => "https://up.example/u" }

        answering_dns([]) do
          apply("providers" => { "up" => provider }, "domains" => { "acme.example" => { "provider" => "up" } })
          assert_match "names the provider nope", refused("domains" => { "acme.example" => { "provider" => "nope" } })
        end

        assert_equal "up", within { DomainClaim.find_by!(domain: "acme.example").provider.key }
      end

      test "an LDAP credential takes its password from the environment and follows it when it changes" do
        document = { "ldap_enabled" => true, "apps" => { "nas" => WIKI }, "ldap_credentials" => { "nas" => { "app" => "nas", "secret_env" => "NAS_LDAP" } } }

        with_env("NAS_LDAP" => "the-first-password-of-the-nas") { 2.times { apply(document) } }
        within do
          assert_equal 1, LdapCredential.live.count
          assert LdapCredential.check("nas", "the-first-password-of-the-nas")
          assert_equal "nas", LdapCredential.named("nas").client.client_id
        end

        with_env("NAS_LDAP" => "the-second-password-of-the-nas") { apply(document) }
        within do
          assert LdapCredential.check("nas", "the-second-password-of-the-nas")
          assert_nil LdapCredential.check("nas", "the-first-password-of-the-nas")
        end

        assert_match "NAS_LDAP holds no secret", refused(document)
        with_env("NAS_LDAP" => "short") { assert_match "at least 20", refused(document) }
      end

      test "an LDAP credential with no password gets one, printed once" do
        document = { "ldap_credentials" => { "nas" => {} } }
        said = apply(document)

        assert within { LdapCredential.check("nas", said.first[/password (\S+)\. /, 1]) }
        assert_empty apply(document)
      end

      test "an event stream is declared with its secret, and applying again changes nothing" do
        document = { "event_streams" => { "siem" => { "url" => "https://siem.example/in", "actions" => [ "login.refused" ], "secret_env" => "SIEM" } } }

        with_env("SIEM" => "a-long-enough-signing-secret") do
          apply(document)
          assert_no_difference(-> { within { Event.count } }) { assert_empty apply(document) }
        end

        held = within { EventStream.find_by!(key: "siem").then { |stream| [ stream.secret, stream.name, stream.actions ] } }
        assert_equal [ "a-long-enough-signing-secret", "Siem", [ "login.refused" ] ], held
      end

      test "key rotation, organizations, provider roles, and sourced groups are declared" do
        provider = { "protocol" => "oauth2", "client_id" => "x", "client_secret" => "s", "authorization_url" => "https://up.example/a",
                     "token_url" => "https://up.example/t", "userinfo_url" => "https://up.example/u", "organization" => "acme",
                     "role_claim" => "teams", "role_map" => { "ops" => "auditor" }, "unmapped_role" => "member" }
        document = {
          "key_rotation_days" => 30, "policies" => { "strict" => { "password_minimum" => 14 } },
          "sign_in_policy" => "strict",
          "organizations" => { "acme" => { "name" => "Acme", "roles" => [ "auditor" ], "sign_in_policy" => "strict" } },
          "providers" => { "up" => provider },
          "groups" => { "all" => { "source" => "group", "parent_labels" => %w[staff acme:auditor] },
                        "staff" => { "source" => "rule", "rule" => [ { "kind" => "email_domain", "value" => "example.com" } ] },
                        "upstream" => { "source" => "provider", "provider" => "up", "upstream_group" => "ops" } }
        }

        2.times { apply(document) }

        assert_equal 30, @tenant.reload.key_rotation_days
        within do
          assert_equal "strict", @tenant.sign_in_policy.key
          assert_equal "strict", Organization.find_by!(key: "acme").sign_in_policy.key
          assert_equal({ "ops" => "auditor" }, Provider.find_by!(key: "up").role_map)
          assert_equal %w[acme:auditor staff], Group.find_by!(key: "all").parent_labels
          assert_equal "up", Group.find_by!(key: "upstream").provider.key
        end
      end

      test "the manage console cannot be declared, and a misspelled group key stops the file" do
        assert_match "manage console", refused("apps" => { Client::CONSOLE_ID => {} })
        assert_match "names membres", refused("groups" => { "staff" => { "membres" => [] } })
      end

      test "one wrong value leaves the whole tenant as it was" do
        apply("apps" => { "wiki" => WIKI })
        refused("name" => "Changed", "prune" => true, "apps" => {}, "event_streams" => { "siem" => { "url" => "nope" } })

        refute_equal "Changed", @tenant.reload.name
        assert within { Client.active.exists?(client_id: "wiki") }
      end
    end
  end
end
