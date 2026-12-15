module Masks
  module Server
    require "test_helper"

    class PrivateKeyJwtTest < ActionDispatch::IntegrationTest
      ASSERTION = ClientAssertion::TYPE
      JWKS_URI = "https://indexer.example.com/jwks.json".freeze

      setup do
        host! host_for(@tenant)
        @key = OpenSSL::PKey::RSA.generate(2048)
        @kid = SecureRandom.uuid
        @service = service
      end

      def public_jwks(key = @key, kid: @kid)
        { "keys" => [ JWT::JWK.new(key.public_key, kid: kid).export.transform_keys(&:to_s) ] }
      end

      def service(**attributes)
        within do
          Client.create!(
            client_id: SecureRandom.uuid, name: "Indexer",
            grant_types: [ Client::CLIENT_CREDENTIALS ], response_types: [],
            resources: [ "https://xixo.example.com/mcp" ], allowed_scopes: "xixo:catalog:read",
            token_endpoint_auth_method: Client::PRIVATE_KEY_JWT, jwks: public_jwks,
            approved_at: Time.current, **attributes
          )
        end
      end

      def assertion(client = @service, key: @key, kid: @kid, alg: "RS256", aud: origin_for(@tenant), **claims)
        now = Time.current.to_i

        JWT.encode({
          "iss" => client.client_id, "sub" => client.client_id, "aud" => aud,
          "iat" => now, "exp" => now + 60, "jti" => SecureRandom.uuid
        }.merge(claims.transform_keys(&:to_s)).compact, key, alg, { kid: kid })
      end

      def grant(signed = assertion, **params)
        token(grant_type: Client::CLIENT_CREDENTIALS, client_assertion_type: ASSERTION, client_assertion: signed, **params)
      end

      test "a client signs in with an assertion made with its own key" do
        body = grant

        assert_equal "xixo:catalog:read", body["scope"], body
        assert_equal @service.client_id, claims_in(body["access_token"])["sub"]
      end

      test "a client signs in with an assertion made with its ML-DSA-65 key" do
        key = MlDsa.generate
        kid = SecureRandom.uuid
        held = service(client_id: SecureRandom.uuid, jwks: { "keys" => [ MlDsa.jwk(key).merge("alg" => "ML-DSA-65", "kid" => kid) ] })

        body = grant(assertion(held, key: key, kid: kid, alg: "ML-DSA-65"))

        assert_equal held.client_id, claims_in(body["access_token"])["sub"], body
      end

      test "an assertion that says ML-DSA-65 but was signed with the client's RSA key is refused" do
        assert_equal "invalid_client", grant(assertion(alg: "ML-DSA-65"))["error"]
      end

      test "an ML-DSA key with its private part, or another ML-DSA size, is refused" do
        key = MlDsa.generate
        public = MlDsa.jwk(key).merge("alg" => "ML-DSA-65")

        assert_raises(ClientKeys::Refused) { ClientKeys.check!({ "keys" => [ public.merge("priv" => "c2VjcmV0") ] }) }
        refused = assert_raises(ClientKeys::Refused) { ClientKeys.check!({ "keys" => [ public.merge("alg" => "ML-DSA-44") ] }) }
        assert_equal "ML-DSA-44 is not an algorithm a client signs with", refused.message
        assert ClientKeys.check!({ "keys" => [ public ] })
      end

      test "the token endpoint itself is an audience an assertion may name" do
        assert grant(assertion(aud: "#{origin_for(@tenant)}/token"))["access_token"]
      end

      test "an assertion is spent the first time it is used" do
        signed = assertion

        assert grant(signed)["access_token"]
        assert_equal "invalid_client", grant(signed)["error"]
      end

      test "an assertion signed by another key is refused" do
        body = grant(assertion(key: OpenSSL::PKey::RSA.generate(2048)))

        assert_equal "invalid_client", body["error"]
        assert_response :unauthorized
      end

      test "an assertion for another audience is refused" do
        assert_equal "invalid_client", grant(assertion(aud: "https://elsewhere.example.com"))["error"]
      end

      test "an assertion that does not name the client as its own issuer is refused" do
        assert_equal "invalid_client", grant(assertion(iss: "somebody"))["error"]
      end

      test "an expired assertion is refused" do
        assert_equal "invalid_client", grant(assertion(exp: 5.minutes.ago.to_i))["error"]
      end

      test "an assertion that would live for a day is refused" do
        assert_equal "invalid_client", grant(assertion(exp: 1.day.from_now.to_i))["error"]
      end

      test "an assertion without a jti is refused" do
        assert_equal "invalid_client", grant(assertion(jti: nil))["error"]
      end

      test "an assertion signed with a shared secret is refused" do
        body = grant(assertion(key: "a-secret-anybody-could-guess", alg: "HS256"))

        assert_equal "invalid_client", body["error"]
      end

      test "an unsigned assertion is refused" do
        now = Time.current.to_i
        unsigned = JWT.encode({ "iss" => @service.client_id, "sub" => @service.client_id, "aud" => origin_for(@tenant),
                                "exp" => now + 60, "jti" => SecureRandom.uuid }, nil, "none")

        assert_equal "invalid_client", grant(unsigned)["error"]
      end

      test "a client that signs assertions cannot fall back to a secret" do
        body = token(grant_type: Client::CLIENT_CREDENTIALS, client_id: @service.client_id, client_secret: "anything")

        assert_equal "invalid_client", body["error"]
      end

      test "a client with a secret cannot present an assertion instead" do
        secretive = within do
          Client.new(client_id: SecureRandom.uuid, name: "Secretive", grant_types: [ Client::CLIENT_CREDENTIALS ],
                     allowed_scopes: "xixo:catalog:read", approved_at: Time.current).tap(&:issue_credentials!)
        end

        assert_equal "invalid_client", grant(assertion(secretive))["error"]
      end

      test "keys are read from a jwks_uri and read again when a new kid turns up" do
        rotated = OpenSSL::PKey::RSA.generate(2048)

        stub_request(:get, JWKS_URI)
          .to_return({ status: 200, body: public_jwks.to_json }, { status: 200, body: public_jwks.to_json },
                     { status: 200, body: public_jwks(rotated, kid: "next").to_json })

        remote = service(jwks: nil, jwks_uri: JWKS_URI)

        assert grant(assertion(remote))["access_token"]
        assert grant(assertion(remote, key: rotated, kid: "next"))["access_token"]
        assert_requested :get, JWKS_URI, times: 3
      end

      test "an unknown kid reads the key set again once per interval, so a stranger cannot make masks fetch it over and over" do
        stub_request(:get, JWKS_URI).to_return(status: 200, body: public_jwks.to_json)

        remote = service(jwks: nil, jwks_uri: JWKS_URI)

        assert grant(assertion(remote))["access_token"]
        fetched = requested_times(JWKS_URI)

        assert_equal "invalid_client", grant(assertion(remote, kid: "made-up"))["error"]
        assert_equal "invalid_client", grant(assertion(remote, kid: "another"))["error"]
        assert_requested :get, JWKS_URI, times: fetched + 1

        travel(ClientKeys::LIFETIME + 1.second) do
          rotated = OpenSSL::PKey::RSA.generate(2048)
          stub_request(:get, JWKS_URI).to_return(status: 200, body: public_jwks(rotated, kid: "next").to_json)

          assert grant(assertion(remote, key: rotated, kid: "next"))["access_token"]
        end
      end

      def requested_times(uri)
        WebMock::RequestRegistry.instance.times_executed(WebMock::RequestPattern.new(:get, uri))
      end

      test "introspection accepts an assertion made out to its own endpoint" do
        access = grant["access_token"]

        post "/introspect", params: {
          token: access, client_assertion_type: ASSERTION,
          client_assertion: assertion(aud: "#{origin_for(@tenant)}/introspect")
        }

        assert JSON.parse(response.body)["active"]
      end

      test "a client registers its keys and is issued no secret" do
        body = register(token_endpoint_auth_method: Client::PRIVATE_KEY_JWT, jwks: public_jwks)

        assert body["client_id"], body
        assert_nil body["client_secret"]
        assert_equal public_jwks, body["jwks"]
      end

      test "registering for private_key_jwt without any keys is refused" do
        assert_equal "invalid_client_metadata", register(token_endpoint_auth_method: Client::PRIVATE_KEY_JWT)["error"]
      end

      test "registering a private key is refused" do
        body = register(token_endpoint_auth_method: Client::PRIVATE_KEY_JWT,
                        jwks: { "keys" => [ JWT::JWK.new(@key).export(include_private: true) ] })

        assert_equal "invalid_client_metadata", body["error"]
        assert_match "public", body["error_description"]
      end

      test "a registered client signs in with an assertion at the end of the code flow" do
        registered = register(token_endpoint_auth_method: Client::PRIVATE_KEY_JWT, jwks: public_jwks)
        client = within { Client.find_by!(client_id: registered["client_id"]) }
        actor = create_actor

        code = authorized_code(actor: actor, registration: registered)

        body = token(grant_type: "authorization_code", code: code, redirect_uri: OidcFlow::REDIRECT_URI,
                     code_verifier: verifier, client_assertion_type: ASSERTION, client_assertion: assertion(client))

        assert body["access_token"], body
        assert body["id_token"]
      end

      test "discovery offers private_key_jwt and the algorithms it checks" do
        get "/.well-known/openid-configuration"
        config = JSON.parse(response.body)

        assert_includes config["token_endpoint_auth_methods_supported"], Client::PRIVATE_KEY_JWT
        assert_includes config["token_endpoint_auth_signing_alg_values_supported"], "ES256"
        refute_includes config["token_endpoint_auth_signing_alg_values_supported"], "HS256"
      end
    end
  end
end
