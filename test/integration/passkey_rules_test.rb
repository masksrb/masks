module Masks
  module Server
    require "test_helper"
    require_relative "../support/attested_authenticator"

    class PasskeyRulesTest < ActionDispatch::IntegrationTest
      KEY = AttestedAuthenticator::KEY
      OTHER = AttestedAuthenticator::OTHER

      setup do
        host! host_for(@tenant)

        @actor = create_actor(@tenant, email: "owner@example.com")
        @maker = AttestedAuthenticator::Maker.new

        within do
          describe_model(KEY, "Maker Key 5")
          describe_model(OTHER, "Maker Key 4")
          @policy = SignInPolicy.create!(key: "house", name: "House")
          @tenant.update!(sign_in_policy: @policy)
        end
      end

      def describe_model(aaguid, name, maker: @maker, **held)
        Authenticator.create!(aaguid: aaguid, name: name, source: "mds", statuses: [], attestation_roots: [ maker.encoded ], **held)
      end

      def rules(**held)
        within { @policy.reload.update!(**held) }
      end

      def key(**held)
        AttestedAuthenticator.new(origin_for(@tenant), maker: @maker, **held)
      end

      def enroll(device)
        sign_in_as(@actor) unless @entered
        @entered = true

        post "/account/passkeys/challenge"
        @offered = JSON.parse(response.body)

        post "/account/passkeys", params: { credential: JSON.generate(device.register(@offered)), name: "Key" }

        within { Passkey.where(actor_id: @actor.id).newest_first.first }
      end

      def login(event, **params)
        post "/login", params: { event: event, **params }, as: :json

        JSON.parse(response.body)
      end

      def enter_with(device)
        reset!
        host! host_for(@tenant)
        offer = login("passkey:challenge")

        login("passkey:verify", passkey: JSON.generate(device.assert(offer.dig("passkey", "options"))))
      end

      test "attestation is asked for only while a policy needs it" do
        enroll(key)
        assert_equal "none", @offered["attestation"]

        rules(passkey_attestation: true)
        enroll(key)

        assert_equal "direct", @offered["attestation"]
      end

      test "an attested key on the list is added and signs in" do
        rules(passkey_models: [ KEY ])
        device = key
        passkey = enroll(device)

        assert passkey.attested?
        assert_equal KEY, passkey.aaguid
        assert enter_with(device)["settled"]
      end

      test "a listed AAGUID with no attestation never satisfies the list" do
        rules(passkey_models: [ KEY ])

        assert_nil enroll(AttestedAuthenticator.new(origin_for(@tenant)))
        assert_equal "That passkey was not added. Its model is not accepted here. Accepted models: Maker Key 5.", flash[:alert]
      end

      test "an attestation from another maker's root does not count" do
        rules(passkey_attestation: true)

        assert_nil enroll(AttestedAuthenticator.new(origin_for(@tenant), maker: AttestedAuthenticator::Maker.new))
      end

      test "a certificate for one model does not vouch for another" do
        rules(passkey_models: [ KEY ])

        assert_nil enroll(key(certified: OTHER))
      end

      test "a self attestation never counts" do
        rules(passkey_attestation: true)
        device = AttestedAuthenticator.new(origin_for(@tenant))
        device.define_singleton_method(:statement) do |_|
          { "fmt" => "packed", "attStmt" => { "alg" => -7, "sig" => "x" } }
        end

        assert_nil enroll(device)
      end

      test "a verified attestation for a model that is not listed is refused" do
        rules(passkey_models: [ KEY ])

        assert_nil enroll(key(aaguid: OTHER))
      end

      test "a model with no stored roots cannot be attested" do
        within { Authenticator.describing(KEY).update!(attestation_roots: []) }
        rules(passkey_attestation: true)

        assert_nil enroll(key)
      end

      test "without rules, a passkey is added whatever its attestation says" do
        passkey = enroll(AttestedAuthenticator.new(origin_for(@tenant), maker: AttestedAuthenticator::Maker.new))

        assert_not passkey.attested?
      end

      test "a compromised model is refused when it is added and when it signs in" do
        device = key
        enroll(device)
        within { Authenticator.describing(KEY).update!(compromised_at: Time.current, statuses: %w[REVOKED]) }

        assert enter_with(device)["settled"]

        rules(refuse_compromised_passkeys: true)
        body = enter_with(device)

        assert_not body["settled"]
        assert_includes body["warnings"], "passkey-compromised"
        assert_equal "passkey_compromised", within { Event.where(action: Event::LOGIN_REFUSED).last.details["reason"] }

        within { Passkey.destroy_all }
        sign_in_as(@actor)
        post "/account/passkeys/challenge"
        post "/account/passkeys", params: { credential: JSON.generate(key.register(JSON.parse(response.body))) }

        assert_match(/FIDO Alliance reports/, flash[:alert])
      end

      test "a passkey added before the rules is refused, and the second factor page says so" do
        device = AttestedAuthenticator.new(origin_for(@tenant))
        enroll(device)
        rules(passkey_attestation: true)

        assert_includes enter_with(device)["warnings"], "passkey-unattested"

        login("identify", identifier: @actor.nickname)
        body = login("password", password: "password")

        assert_equal "second-factor", body["prompt"]
        assert_not body.dig("secondFactors", "passkey")
        assert body.dig("secondFactors", "passkeyRefused")

        get "/login"
        assert_match "is not accepted here any more", response.body

        offer = login("passkey:challenge")
        body = login("passkey:verify", passkey: JSON.generate(device.assert(offer.dig("passkey", "options"))))

        assert_includes body["warnings"], "passkey-unattested"
        assert_not body["settled"]
      end

      test "a backup code lets the person in, and their account page marks the passkey" do
        enroll(AttestedAuthenticator.new(origin_for(@tenant)))
        codes = within { @actor.reload.generate_backup_codes! }
        rules(passkey_attestation: true)
        reset!
        host! host_for(@tenant)

        login("identify", identifier: @actor.nickname)
        login("password", password: "password")
        login("use-backup-code")
        assert login("backup", backup_code: codes.first)["settled"]

        get "/"
        assert_match "it did not prove its model when it was added", response.body
      end

      test "the protect step refuses a model outside the list and names the ones it takes" do
        rules(passkey_models: [ KEY ], second_factor_required: true)

        login("identify", identifier: @actor.nickname)
        body = login("password", password: "password")
        assert_equal "protect", body["prompt"]
        assert_equal [ "Maker Key 5" ], body.dig("protection", "passkeys", "accepted")

        offer = login("protect:passkey-challenge").dig("protection", "passkeys", "options")
        body = login("protect:passkey", passkey: JSON.generate(key(aaguid: OTHER).register(offer)))
        assert_includes body["warnings"], "passkey-model-refused"
        assert_equal 0, within { Passkey.count }

        offer = login("protect:passkey-challenge").dig("protection", "passkeys", "options")
        login("protect:passkey", passkey: JSON.generate(key.register(offer)))
        assert_equal 1, within { Passkey.where(attested: true).count }
      end

      test "signup with a refused passkey makes no account" do
        rules(passkey_models: [ KEY ], signup: true, proof_of_work: 0)

        login("identify", identifier: "new@example.com")
        login("signup", nickname: "newcomer", email: "new@example.com")
        offer = login("signup:passkey-challenge").dig("signup", "passkeyOptions")
        assert offer

        body = login("signup:passkey", passkey: JSON.generate(key(aaguid: OTHER).register(offer)))

        assert_includes body["warnings"], "passkey-model-refused"
        assert_not within { Actor.exists?(email: "new@example.com") }
      end

      test "the manage API counts who a change locks out, and refuses to lock out every manager" do
        within { @actor.update_columns(scopes: "openid profile email masks:manage") }
        enable_otp(@actor)
        console = create_client(
          @tenant, allowed_scopes: "openid profile email #{Scopes.join(ManageRoles::SCOPES)}",
                   approved_at: Time.current, grant_types: [ "authorization_code", "refresh_token" ]
        )
        bearer = manage_bearer(@actor, console)
        within do
          member = create_actor(@tenant, nickname: "member", email: "member@example.com", password: nil, activated_at: Time.current)
          Passkey.create!(actor: member, external_id: "m", public_key: "key", sign_count: 0, user_verified: true)
        end

        body = manage("query($policy: ID) {
          passkeyModels { aaguid name }
          passkeyLockout(policy: $policy, passkeyAttestation: true) { refused lockedOut managersLockedOut everyManager }
        }", bearer: bearer, policy: "house")["data"]

        assert_equal [ "Maker Key 4", "Maker Key 5" ], body["passkeyModels"].pluck("name")
        assert_equal({ "refused" => 1, "lockedOut" => 1, "managersLockedOut" => 0, "everyManager" => false }, body["passkeyLockout"])

        saving = "mutation($models: [String!]) {
          updateSignInPolicy(key: \"house\", passkeyModels: $models, refuseCompromisedPasskeys: true) { signInPolicy { passkeyModels refuseCompromisedPasskeys } }
        }"
        saved = manage(saving, bearer: bearer, models: [ KEY ])

        assert_equal [ KEY ], saved.dig("data", "updateSignInPolicy", "signInPolicy", "passkeyModels")

        manage(saving, bearer: bearer, models: [])
        within do
          @actor.reload.update!(otp_secret: nil, otp_enabled_at: nil)
          Passkey.create!(actor: @actor, external_id: "mine", public_key: "key", sign_count: 0, user_verified: true)
        end

        assert_match(/lock out every manager/, manage(saving, bearer: bearer, models: [ KEY ])["errors"].first["message"])
      end

      test "an organization's rules apply to a session that a refused passkey started" do
        within do
          passkey = Passkey.create!(actor: @actor, external_id: "old", public_key: "key", sign_count: 0, user_verified: true)
          strict = SignInPolicy.create!(key: "strict", name: "Strict", passkey_attestation: true)
          session = Session.start!(actor: @actor, first_factor: { "factor" => "passkey", "passkey_id" => passkey.id })
          entry = Login.new(store: {}, session: session)

          assert entry.send(:refused_passkey?, strict, session.first_factored_by["passkey_id"])
          assert_not entry.send(:refused_passkey?, @policy, session.first_factored_by["passkey_id"])
        end
      end
    end
  end
end
