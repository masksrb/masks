module Masks
  module Server
    require "test_helper"

    class PasskeyLockoutTest < ActiveSupport::TestCase
      KEY = "11111111-2222-4333-8444-555555555555".freeze

      setup do
        @policy = within { SignInPolicy.create!(key: "house", name: "House") }
      end

      def holding(nickname, password: nil, attested: false, scopes: nil, **held)
        within do
          actor = create_actor(@tenant, nickname: nickname, email: "#{nickname}@example.com", password: password, activated_at: Time.current, **held)
          actor.update_columns(scopes: scopes) if scopes
          Passkey.create!(actor: actor, external_id: nickname, public_key: "key", sign_count: 0, user_verified: true, aaguid: KEY, attested: attested)
          actor
        end
      end

      def lockout(**rules)
        PasskeyLockout.new(SignInPolicy.new(key: "x", name: "X", **rules))
      end

      test "no rules lock out nobody" do
        holding("ada")

        within { assert_equal [ 0, 0 ], lockout.then { |found| [ found.refused, found.locked_out ] } }
      end

      test "a passkey alone is locked out, and one that is attested is not" do
        holding("ada")
        holding("grace", attested: true)

        within do
          found = lockout(passkey_attestation: true)

          assert_equal 1, found.refused
          assert_equal 1, found.locked_out
        end
      end

      test "a password still needs a second factor the rules leave" do
        holding("ada", password: "password")
        within { holding("grace", password: "password").generate_backup_codes! }

        within do
          found = lockout(passkey_attestation: true)

          assert_equal 2, found.refused
          assert_equal 1, found.locked_out
        end
      end

      test "an organization's policy counts its own members" do
        member = holding("ada")
        holding("grace")

        within do
          organization = Organization.create!(key: "acme", name: "Acme")
          organization.update!(sign_in_policy: @policy)
          Membership.create!(organization: organization, actor: member, role: Organization::OWNER)
          @policy.assign_attributes(passkey_attestation: true)

          assert_equal 1, PasskeyLockout.new(@policy).locked_out
          assert_equal 2, PasskeyLockout.new(@policy, everyone: true).locked_out
        end
      end

      test "the default policy cannot lock out every manager, by any route" do
        holding("ada", scopes: "openid masks:manage")

        within do
          @tenant.update!(sign_in_policy: @policy)

          assert_not @policy.update(passkey_attestation: true)
          assert_match(/lock out every manager/, @policy.errors.full_messages.first)

          strict = SignInPolicy.create!(key: "strict", name: "Strict", passkey_models: [ KEY ])
          @tenant.reload

          assert_not @tenant.update(sign_in_policy: strict)
          assert_match(/lock out every manager/, @tenant.errors.full_messages.first)
        end

        holding("grace", attested: true, scopes: "openid masks:manage")

        within do
          assert @policy.reload.update(passkey_attestation: true)
          assert_equal 1, PasskeyLockout.new(@policy).managers_locked_out
        end
      end

      test "the console's own policy is guarded like the default" do
        holding("ada", scopes: "openid masks:manage")

        within do
          console = Client.create!(client_id: Client::CONSOLE_ID, name: "Console", redirect_uris: [ "https://example.com/callback" ])
          strict = SignInPolicy.create!(key: "strict", name: "Strict", passkey_attestation: true)

          assert_not console.update(sign_in_policy: strict)

          console.reload.update!(sign_in_policy: @policy)

          assert_not @policy.update(passkey_attestation: true)
        end
      end

      test "a model list takes AAGUIDs and nothing else" do
        within do
          assert @policy.update(passkey_models: [ " #{KEY.upcase} ", KEY ])
          assert_equal [ KEY ], @policy.passkey_models
          assert_not @policy.update(passkey_models: [ "yubikey" ])
          assert_not @policy.update(passkey_models: [ PasskeyRules::NO_MODEL ])
        end
      end

      test "the metadata refresh keeps each model's attestation roots" do
        key = OpenSSL::PKey::EC.generate("prime256v1")
        root = OpenSSL::X509::Certificate.new.tap do |cert|
          cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=Root")
          cert.public_key = key
          cert.not_before = Time.current
          cert.not_after = 1.day.from_now
          cert.sign(key, "SHA256")
        end
        statement = Struct.new(:description, :icon, :attestation_root_certificates).new("Key", nil, [ root ])
        held = Authenticators.record(Struct.new(:aaguid, :status_reports, :metadata_statement).new(KEY, [], statement))

        assert_equal [ root.to_der ], held.reload.attestation_certificates.map(&:to_der)
        assert_includes Authenticator.attestable, held
      end

      test "MASKS_CONFIG sets the rules" do
        within do
          Declared.new("policies" => { "staff" => {
            "passkey_attestation" => true, "passkey_models" => [ KEY ], "refuse_compromised_passkeys" => true
          } }).apply!

          policy = SignInPolicy.find_by!(key: "staff")

          assert policy.passkey_attestation
          assert policy.refuse_compromised_passkeys
          assert_equal [ KEY ], policy.passkey_models
        end
      end
    end
  end
end
