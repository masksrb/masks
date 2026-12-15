module Masks
  module Server
    require "test_helper"

    class SigningAlgorithmsTest < ActionDispatch::IntegrationTest
      setup do
        @actor = create_actor
        host! host_for(@tenant)
      end

      def header_of(jwt)
        JWT.decode(jwt, nil, false).last
      end

      def published
        get "/.well-known/jwks.json"
        JSON.parse(response.body)["keys"]
      end

      test "a client that asks for ES256 gets ID and logout tokens signed with the tenant's EC key, and the JWKS publishes it" do
        registration = register(id_token_signed_response_alg: "ES256")
        assert_equal "ES256", registration["id_token_signed_response_alg"]

        granted = access_token_for(actor: @actor, registration: registration)
        id_header = header_of(granted["id_token"])

        assert_equal "ES256", id_header["alg"]
        assert_equal "RS256", header_of(granted["access_token"])["alg"], "access tokens follow the tenant"
        assert_equal @actor.uuid, claims_in(granted["id_token"])["sub"]

        key = published.find { |held| held["kid"] == id_header["kid"] }
        assert_equal({ "kty" => "EC", "crv" => "P-256", "alg" => "ES256", "use" => "sig" }, key.slice("kty", "crv", "alg", "use"))

        client = within { Client.find_by!(client_id: registration["client_id"]) }
        logout = within { issuer_for(@tenant).logout_token(client: client, subject: @actor.uuid) }
        assert_equal "ES256", header_of(logout)["alg"]
      end

      test "a tenant signing with ES256 mints EC access tokens, keeps an RSA key for SAML, and says so in discovery" do
        within { @tenant.update!(signing_algorithm: "ES256") }
        registration = register

        granted = access_token_for(actor: @actor, registration: registration)

        assert_equal "ES256", header_of(granted["access_token"])["alg"]
        assert_equal "ES256", header_of(granted["id_token"])["alg"]
        assert_kind_of OpenSSL::PKey::RSA, within { issuer_for(@tenant).key(SigningKey::RSA).private_key }

        get "/saml/metadata"
        assert_response :success

        get "/.well-known/openid-configuration"
        assert_equal %w[RS256 ES384 ES256 ML-DSA-65], JSON.parse(response.body)["id_token_signing_alg_values_supported"]
        assert_equal %w[ES256 RS256], published.map { |key| key["alg"] }.uniq.sort
      end

      test "a tenant signing with ES384 mints tokens with a P-384 key and hashes the access token with SHA-384" do
        within { @tenant.update!(signing_algorithm: "ES384") }
        registration = register

        granted = access_token_for(actor: @actor, registration: registration)
        id_header = header_of(granted["id_token"])
        digest = OpenSSL::Digest::SHA384.digest(granted["access_token"])

        assert_equal "ES384", header_of(granted["access_token"])["alg"]
        assert_equal "ES384", id_header["alg"]
        assert_equal Base64.urlsafe_encode64(digest[0, 24], padding: false), claims_in(granted["id_token"])["at_hash"]

        key = published.find { |held| held["kid"] == id_header["kid"] }
        assert_equal({ "kty" => "EC", "crv" => "P-384", "alg" => "ES384", "use" => "sig" }, key.slice("kty", "crv", "alg", "use"))
        JWT.decode(granted["id_token"], JWT::JWK.import(key).verify_key, true, algorithms: [ "ES384" ], verify_aud: false)
      end

      test "a client that asks for ML-DSA-65 gets ID and logout tokens signed with ML-DSA-65 and no access token hash" do
        registration = register(id_token_signed_response_alg: "ML-DSA-65")
        assert_equal "ML-DSA-65", registration["id_token_signed_response_alg"]

        granted = access_token_for(actor: @actor, registration: registration)
        id_header = header_of(granted["id_token"])

        assert_equal "ML-DSA-65", id_header["alg"]
        assert_equal "RS256", header_of(granted["access_token"])["alg"], "access tokens follow the tenant"
        assert_nil claims_in(granted["id_token"])["at_hash"]

        key = published.find { |held| held["kid"] == id_header["kid"] }
        assert_equal({ "kty" => "AKP", "alg" => "ML-DSA-65", "use" => "sig" }, key.slice("kty", "alg", "use"))
        assert_equal 1952, Base64.urlsafe_decode64(key["pub"]).bytesize

        verified, = JWT.decode(granted["id_token"], MlDsa.public_key(key), true, algorithms: [ "ML-DSA-65" ], verify_aud: false)
        assert_equal @actor.uuid, verified["sub"]

        client = within { Client.find_by!(client_id: registration["client_id"]) }
        logout = within { issuer_for(@tenant).logout_token(client: client, subject: @actor.uuid) }
        assert_equal "ML-DSA-65", header_of(logout)["alg"]
        assert_equal @actor.uuid, within { issuer_for(@tenant).verify(logout, typ: "logout+jwt", required: %w[sub]) }["sub"]
      end

      test "a client that asks for ML-DSA-65 access tokens gets them, and masks accepts them" do
        registration = register(access_token_signed_response_alg: "ML-DSA-65")
        assert_equal "ML-DSA-65", registration["access_token_signed_response_alg"]

        granted = access_token_for(actor: @actor, registration: registration)
        assert_equal "ML-DSA-65", header_of(granted["access_token"])["alg"]
        assert_equal "RS256", header_of(granted["id_token"])["alg"], "ID tokens follow their own setting"

        get "/userinfo", headers: { "HTTP_AUTHORIZATION" => "Bearer #{granted['access_token']}" }
        assert_response :success
        assert_equal @actor.uuid, response.parsed_body["sub"]

        refreshed = token(grant_type: "refresh_token", refresh_token: granted["refresh_token"],
                          client_id: registration["client_id"], client_secret: registration["client_secret"])
        assert_equal "ML-DSA-65", header_of(refreshed["access_token"])["alg"]
      end

      test "access tokens for the manage API alone are signed with ML-DSA-65, and the manage API accepts them" do
        owner = create_actor(@tenant, nickname: "boss", scopes: "openid profile email masks:manage")
        console = create_client(@tenant, allowed_scopes: "openid profile email masks:manage", approved_at: Time.current,
                                         grant_types: [ "authorization_code" ])

        bearer = manage_bearer(owner, console)
        assert_equal "ML-DSA-65", header_of(bearer)["alg"]

        reset!
        host! host_for(@tenant)
        answer = manage("{ tenant { subdomain } }", bearer: bearer)
        assert_equal @tenant.subdomain, answer.dig("data", "tenant", "subdomain")
      end

      test "a client's own choice wins over the manage API's ML-DSA-65" do
        console = create_client(@tenant, allowed_scopes: "openid masks:manage", access_token_signed_response_alg: "ES384")

        assert_equal "ES384", within { issuer_for(@tenant).access_algorithm(console, [ issuer_for(@tenant).manage_resource ]) }
        assert_equal "RS256", within { issuer_for(@tenant).access_algorithm(nil, [ issuer_for(@tenant).manage_resource, "https://api.example.com" ]) }
      end

      test "a tenant does not sign every token with ML-DSA-65" do
        assert_raises(ActiveRecord::RecordInvalid) { within { @tenant.update!(signing_algorithm: "ML-DSA-65") } }
      end

      test "a new RSA signing key is 4096 bits" do
        assert_equal 4096, within { SigningKey.rotate!(tenant: @tenant, algorithm: SigningKey::RSA).private_key.n.num_bits }
      end

      test "a passkey may use ML-DSA-65, P-384, or P-521, and P-256 still works for the authenticators that offer nothing else" do
        offered = within { RelyingParty.for(@tenant, origin_for(@tenant)).registration_options(@actor) }.pub_key_cred_params.map { |held| held[:alg] }

        assert_equal [ -49, -35, -36, -7, -37, -257 ], offered
      end

      test "an algorithm masks does not sign with is refused at registration and in the tenant settings" do
        refused = register(id_token_signed_response_alg: "HS256")

        assert_equal "invalid_client_metadata", refused["error"]
        assert_raises(ActiveRecord::RecordInvalid) { within { @tenant.update!(signing_algorithm: "EdDSA") } }
      end

      test "each algorithm rotates on its own" do
        within { @tenant.update!(signing_algorithm: "ES256") }
        rsa = within { @tenant.signing_key(SigningKey::RSA) }
        ec = within { @tenant.signing_key(SigningKey::EC) }

        rotated = within { SigningKey.rotate!(tenant: @tenant, algorithm: SigningKey::EC) }

        assert within { ec.reload.retired_at.present? }
        assert_nil within { rsa.reload.retired_at }
        assert_equal [ rotated.kid, rsa.kid ].sort, within { SigningKey.active.pluck(:kid) }.sort
      end
    end
  end
end
