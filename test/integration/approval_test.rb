module Masks
  module Server
    require "test_helper"

    class ApprovalTest < ActionDispatch::IntegrationTest
      ADMIN = "app:admin".freeze
      GRANTS = [ "authorization_code", "refresh_token", ApprovalKey::GRANT_TYPE ].freeze

      setup do
        within(@tenant) { @tenant.update!(dynamic_registration: Tenant::REGISTRATION_ANYTHING) }
        @actor = create_actor(email: "owner@probe.example.com", name: "Owner",
                              scopes: "openid profile email offline_access app:read #{ADMIN}")
        @registration = register(scope: "openid offline_access app:read #{ADMIN} masks:approve", grant_types: GRANTS,
                                 token_endpoint_auth_method: "none")
        @key = OpenSSL::PKey::EC.generate("prime256v1")
        @refresh = sign_in
      end

      def sign_in(scope: "openid offline_access app:read masks:approve", registration: @registration)
        host! host_for(@tenant)
        sign_in_as(@actor) unless @signed_in
        @signed_in = true
        authorize(client_id: registration["client_id"], scope: scope, state: SecureRandom.hex(4))
        consent! if awaiting_consent?

        body = token(grant_type: "authorization_code", code: code_from, redirect_uri: REDIRECT_URI, code_verifier: verifier,
                     client_id: registration["client_id"])
        assert body["refresh_token"].present?, body.inspect
        body["refresh_token"]
      end

      def jwk(key = @key)
        JWT::JWK.new(key).export.stringify_keys.slice("kty", "crv", "x", "y")
      end

      def assertion(scope, refresh: @refresh, key: @key, typ: ApprovalAssertion::TYPE, header: {}, **claims)
        payload = {
          iss: @registration["client_id"], aud: "http://#{host_for(@tenant)}", iat: Time.current.to_i,
          jti: SecureRandom.uuid, rth: Proof.digest(refresh), scope: scope
        }.merge(claims).compact

        JWT.encode(payload, key, "ES256", { typ: typ }.merge(header))
      end

      def enroll(refresh: @refresh, key: @key, jwk: self.jwk(key), assertion: nil, client_id: @registration["client_id"])
        assertion ||= self.assertion(Scopes::APPROVE, refresh: refresh, key: key, header: { jwk: jwk })
        post "/approval_keys", params: { client_id: client_id, refresh_token: refresh, assertion: assertion }
        JSON.parse(response.body)
      end

      def approve(scope = ADMIN, refresh: @refresh, client_id: @registration["client_id"], assertion: nil, **claims)
        token(grant_type: ApprovalKey::GRANT_TYPE, client_id: client_id, refresh_token: refresh, scope: scope,
              assertion: assertion || self.assertion(scope, refresh: refresh, **claims))
      end

      def assert_untouched
        body = token(grant_type: "refresh_token", client_id: @registration["client_id"], refresh_token: @refresh)
        assert body["access_token"].present?, body.inspect
        refute_includes Scopes.list(body["scope"]), ADMIN
      end

      test "a key added after sign-in approves a scope without a page" do
        held = enroll
        assert_response :created, held.inspect
        assert_equal "no-store", response.headers["Cache-Control"]

        body = approve
        assert_response :ok, body.inspect
        assert_includes Scopes.list(body["scope"]), ADMIN
        assert_includes Scopes.list(body["scope"]), "app:read"

        again = token(grant_type: "refresh_token", client_id: @registration["client_id"], refresh_token: body["refresh_token"])
        assert_includes Scopes.list(again["scope"]), ADMIN

        within(@tenant) do
          assert_includes Scopes.list(Consent.live.find_by!(actor: @actor).scopes), ADMIN
          assert_equal [ ADMIN ], Event.find_by!(action: Event::APPROVAL_KEY_USED, actor: @actor).details["scopes"]
          assert Event.exists?(action: Event::APPROVAL_KEY_ADDED, actor: @actor)
        end
      end

      test "a key keeps working after the refresh token rotates" do
        enroll
        @refresh = token(grant_type: "refresh_token", client_id: @registration["client_id"], refresh_token: @refresh)["refresh_token"]

        assert_includes Scopes.list(approve["scope"]), ADMIN
      end

      test "an approval does not lengthen the consent" do
        ends = 3.days.from_now.change(usec: 0)
        within(@tenant) { Consent.find_by!(actor: @actor).update!(expires_at: ends) }
        enroll
        approve

        assert_equal ends, within(@tenant) { Consent.find_by!(actor: @actor).expires_at }
      end

      test "a scope the account does not hold is refused and the sign-in stays" do
        within(@tenant) { @actor.update!(scopes: "openid offline_access app:read") }
        enroll

        assert_equal "invalid_scope", approve["error"]
        assert_untouched
      end

      test "a scope the client did not register is refused" do
        within(@tenant) { Client.find_by!(client_id: @registration["client_id"]).update!(allowed_scopes: "openid offline_access app:read masks:approve") }
        enroll

        assert_equal "invalid_scope", approve["error"]
        assert_untouched
      end

      test "a tenant that limits registration decides whether apps may approve" do
        within(@tenant) { @tenant.update!(dynamic_registration: Tenant::REGISTRATION_BOUNDED, dynamic_client_scopes: "openid offline_access app:read") }

        held = register(scope: "openid app:read masks:approve", grant_types: GRANTS)

        assert_equal "app:read openid", held["scope"]
      end

      test "masks' own scopes are never approved in an app" do
        within(@tenant) { @actor.update!(scopes: "#{@actor.scopes} masks:manage") }
        enroll

        assert_equal "invalid_scope", approve("masks:manage")["error"]
        assert_equal "invalid_scope", approve("masks:approve")["error"]
        assert_equal "invalid_scope", approve("masks:delegate:github")["error"]
        assert_untouched
      end

      test "a sign-in without a key approves nothing" do
        assert_equal "invalid_grant", approve["error"]
        assert_untouched
      end

      test "another key approves nothing" do
        enroll

        assert_equal "invalid_grant", approve(key: OpenSSL::PKey::EC.generate("prime256v1"))["error"]
        assert_untouched
      end

      {
        "for another client" => { iss: "someone-else" },
        "for another server" => { aud: "https://other.example.com" },
        "for another refresh token" => { rth: Proof.digest("other") },
        "without a refresh token" => { rth: nil },
        "for other scopes" => { scope: "app:read" },
        "made long ago" => -> { { iat: 5.minutes.ago.to_i } },
        "made in the future" => -> { { iat: 5.minutes.from_now.to_i } },
        "without a time" => { iat: nil },
        "without an id" => { jti: nil },
        "of another type" => { typ: "dpop+jwt" }
      }.each do |name, wrong|
        test "an approval #{name} is refused" do
          enroll
          wrong = wrong.call if wrong.is_a?(Proc)
          given = assertion(wrong.fetch(:scope, ADMIN), **wrong.except(:scope))

          assert_equal "invalid_grant", approve(assertion: given)["error"]
          assert_untouched
        end
      end

      test "an unsigned approval is refused" do
        enroll
        forged = JWT.encode({ iss: @registration["client_id"], aud: "http://#{host_for(@tenant)}", iat: Time.current.to_i, jti: "1",
                              rth: Proof.digest(@refresh), scope: ADMIN }, nil, "none", { typ: ApprovalAssertion::TYPE })

        assert_equal "invalid_grant", approve(assertion: forged)["error"]
        assert_untouched
      end

      test "an approval works once" do
        enroll
        within(@tenant) { assert Replay.first?("approval", "seen", within: Proof.thumbprint(jwk), expires_in: 60) }

        assert_equal "invalid_grant", approve(jti: "seen")["error"]
        assert_untouched
      end

      test "another client cannot use the refresh token" do
        enroll
        other = register(client_name: "Other", scope: "openid offline_access #{ADMIN} masks:approve", grant_types: GRANTS,
                         token_endpoint_auth_method: "none")

        assert_equal "invalid_grant", approve(client_id: other["client_id"])["error"]
        assert_equal "invalid_request", enroll(client_id: other["client_id"])["error"]
        assert_untouched
      end

      test "a key is added only where the person agreed to it" do
        plain = sign_in(scope: "openid offline_access app:read")

        held = enroll(refresh: plain)
        assert_equal "nobody agreed to let this client approve scopes", held["error_description"]
      end

      test "a key is added only soon after signing in" do
        travel 16.minutes do
          assert_equal "an approval key is added within 15 minutes of signing in", enroll["error_description"]
        end
      end

      test "a client that did not register the grant adds no key and approves nothing" do
        enroll
        within(@tenant) { Client.find_by!(client_id: @registration["client_id"]).update!(grant_types: %w[authorization_code refresh_token]) }

        assert_equal "invalid_request", enroll["error"]
        assert_equal "unauthorized_client", approve["error"]
        assert_untouched
      end

      test "a key that is private, of another curve, or not the signer is refused" do
        assert_equal "invalid_grant", enroll(jwk: JWT::JWK.new(@key).export(include_private: true).stringify_keys)["error"]
        assert_equal "invalid_grant", enroll(jwk: JWT::JWK.new(OpenSSL::PKey::EC.generate("secp384r1")).export.stringify_keys)["error"]
        assert_equal "invalid_grant", enroll(jwk: jwk(OpenSSL::PKey::EC.generate("prime256v1")))["error"]
        assert_equal "invalid_grant", enroll(jwk: { "kty" => "EC", "crv" => "P-256", "x" => "AA", "y" => "AA" })["error"]
        assert_equal "invalid_grant", enroll(assertion: "nonsense")["error"]
      end

      test "withdrawing access ends the key" do
        enroll
        delete "/account/apps/#{@registration['client_id']}"

        assert_equal "invalid_grant", approve["error"]
        within(@tenant) { assert_empty ApprovalKey.live.where(actor: @actor) }
      end

      test "a withdrawn consent stops approvals" do
        enroll
        within(@tenant) { Consent.find_by!(actor: @actor).revoke! }

        assert_equal "invalid_grant", approve["error"]
      end

      test "an ended session stops approvals" do
        enroll
        within(@tenant) { Session.where(actor: @actor).find_each(&:revoke!) }

        assert_equal "invalid_grant", approve["error"]
      end

      test "signing out of the app ends the key" do
        enroll
        post "/revoke", params: { token: @refresh, client_id: @registration["client_id"] }

        within(@tenant) { assert_empty ApprovalKey.live.where(actor: @actor) }
      end

      test "a key from one sign-in does nothing for another" do
        enroll
        other = sign_in

        assert_equal "invalid_grant", approve(refresh: other)["error"]
      end

      test "a suspended person approves nothing" do
        enroll
        within(@tenant) { @actor.suspend!(reason: Actor::Suspension::MANAGER) }

        assert_equal "invalid_grant", approve["error"]
      end

      test "a spent refresh token ends the whole sign-in" do
        enroll
        spent = @refresh
        approve

        assert_equal "invalid_grant", approve(refresh: spent)["error"]
        within(@tenant) { assert_empty Token.live.where(actor: @actor, client: Client.find_by!(client_id: @registration["client_id"])) }
      end

      test "a sign-in holds one key, and another cannot take its place" do
        enroll
        first = @key
        @key = OpenSSL::PKey::EC.generate("prime256v1")

        assert_equal "this sign-in already holds an approval key", enroll["error_description"]
        assert_includes Scopes.list(approve(key: first)["scope"]), ADMIN
      end

      test "entering a password later does not let an old sign-in add a key" do
        travel 3.days do
          within(@tenant) { Session.where(actor: @actor).update_all(authenticated_at: Time.current) }

          assert_equal "an approval key is added within 15 minutes of signing in", enroll["error_description"]
        end
      end

      test "a key or an approval that is not shaped like one is refused" do
        assert_equal "invalid_grant", enroll(jwk: jwk.merge("x" => 5))["error"]
        assert_equal "invalid_grant", enroll(jwk: jwk.merge("y" => [ "a" ]))["error"]

        listed = JWT.encode([ "list" ], @key, "ES256", { typ: ApprovalAssertion::TYPE, jwk: jwk })
        assert_equal "invalid_grant", enroll(assertion: listed)["error"]
      end

      test "turning registration off keeps an app that could not approve from starting to" do
        plain = register(scope: "openid offline_access app:read", grant_types: GRANTS, token_endpoint_auth_method: "none")
        within(@tenant) { @tenant.update!(dynamic_registration: Tenant::REGISTRATION_OFF) }

        widen = lambda do |registration|
          put "/register/#{registration['client_id']}", params: { scope: "openid offline_access app:read #{ADMIN} masks:approve" }.to_json,
              headers: { "CONTENT_TYPE" => "application/json", "Authorization" => "Bearer #{registration['registration_access_token']}" }
          Scopes.list(JSON.parse(response.body)["scope"])
        end

        refute_includes widen.call(plain), "masks:approve"
        assert_includes widen.call(@registration), "masks:approve"
      end
    end
  end
end
