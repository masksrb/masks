module Masks
  module Server
    require "test_helper"
    require_relative "../support/dpop"

    class DpopTest < ActionDispatch::IntegrationTest
      include DpopProofs

      setup do
        @actor = create_actor(email: "owner@example.com")
        host! host_for(@tenant)
        @registration = register(@tenant)
        @origin = origin_for(@tenant)
      end

      test "the server says which algorithms a proof may be signed with" do
        get "/.well-known/openid-configuration"

        held = JSON.parse(response.body)["dpop_signing_alg_values_supported"]

        assert_includes held, "ES256"
        assert_not_includes held, "none"
        assert_empty held.select { |alg| alg.start_with?("HS") }
      end

      test "a token asked for with a proof is held to the key that made it" do
        granted = bound_token

        assert_equal "DPoP", granted["token_type"]

        claims = claims_in(granted["access_token"])

        assert_equal dpop_jkt, claims.dig("cnf", "jkt")
      end

      test "a proof signed with ML-DSA-65 binds the token, and its thumbprint covers alg, kty, and pub" do
        key = MlDsa.generate
        code = authorized_code(actor: @actor, registration: @registration, scope: "openid profile email offline_access")
        granted = redeem(code, with_dpop(method: :post, url: "#{@origin}/token", key: key))
        jwk = MlDsa.jwk(key).merge("alg" => MlDsa::ALGORITHM)
        expected = Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest(JSON.generate(jwk.slice("alg", "kty", "pub").sort.to_h)), padding: false)

        assert_equal "DPoP", granted["token_type"], granted
        assert_equal expected, claims_in(granted["access_token"]).dig("cnf", "jkt")

        get "/userinfo",
            headers: { "Authorization" => "DPoP #{granted['access_token']}" }
              .merge(with_dpop(method: :get, url: "#{@origin}/userinfo", key: key, access_token: granted["access_token"]))

        assert_response :success

        get "/.well-known/openid-configuration"
        assert_includes JSON.parse(response.body)["dpop_signing_alg_values_supported"], "ML-DSA-65"
      end

      test "a token asked for without a proof is a bearer token as before" do
        granted = access_token_for(actor: @actor, registration: @registration)

        assert_equal "Bearer", granted["token_type"]
        assert_nil claims_in(granted["access_token"])["cnf"]
      end

      test "a bound token opens a resource when the proof comes with it" do
        granted = bound_token

        get "/userinfo",
            headers: {
              "Authorization" => "DPoP #{granted['access_token']}"
            }.merge(
              with_dpop(method: :get, url: "#{@origin}/userinfo", access_token: granted["access_token"])
            )

        assert_response :success
        assert_equal @actor.uuid, JSON.parse(response.body)["sub"]
      end

      test "a bound token is refused when it is presented as a bearer token" do
        granted = bound_token

        get "/userinfo", headers: { "Authorization" => "Bearer #{granted['access_token']}" }

        assert_response :unauthorized
        assert_match(/bound to a key/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a bound token is refused when another key made the proof" do
        granted = bound_token
        stranger = OpenSSL::PKey::EC.generate("prime256v1")

        get "/userinfo",
            headers: {
              "Authorization" => "DPoP #{granted['access_token']}"
            }.merge(
              with_dpop(
                method: :get, url: "#{@origin}/userinfo",
                key: stranger, access_token: granted["access_token"]
              )
            )

        assert_response :unauthorized
        assert_match(/another key/, response.headers["WWW-Authenticate"].to_s)
        assert_match(/error="invalid_token"/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a proof that does not name the token it came with is refused" do
        granted = bound_token

        get "/userinfo",
            headers: {
              "Authorization" => "DPoP #{granted['access_token']}"
            }.merge(with_dpop(method: :get, url: "#{@origin}/userinfo"))

        assert_response :unauthorized
        assert_match(/invalid_dpop_proof/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a proof made for another URL is refused" do
        granted = bound_token

        get "/userinfo",
            headers: {
              "Authorization" => "DPoP #{granted['access_token']}"
            }.merge(
              with_dpop(
                method: :get, url: "#{@origin}/manage",
                access_token: granted["access_token"]
              )
            )

        assert_response :unauthorized
        assert_match(/another URL/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a proof made for another method is refused" do
        granted = bound_token

        get "/userinfo",
            headers: {
              "Authorization" => "DPoP #{granted['access_token']}"
            }.merge(
              with_dpop(
                method: :post, url: "#{@origin}/userinfo",
                access_token: granted["access_token"]
              )
            )

        assert_response :unauthorized
        assert_match(/another method/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a proof is good for one request and no more" do
        granted = bound_token
        held = with_dpop(method: :get, url: "#{@origin}/userinfo", access_token: granted["access_token"])
        headers = { "Authorization" => "DPoP #{granted['access_token']}" }.merge(held)

        get "/userinfo", headers: headers

        assert_response :success

        get "/userinfo", headers: headers

        assert_response :unauthorized
        assert_match(/already been used/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a proof made too long ago is refused" do
        granted = bound_token

        get "/userinfo",
            headers: {
              "Authorization" => "DPoP #{granted['access_token']}"
            }.merge(
              with_dpop(
                method: :get, url: "#{@origin}/userinfo",
                access_token: granted["access_token"],
                iat: 10.minutes.ago.to_i
              )
            )

        assert_response :unauthorized
        assert_match(/too long ago/, response.headers["WWW-Authenticate"].to_s)
      end

      test "a proof is good for 90 seconds, and for 30 ahead of time" do
        granted = bound_token
        now = Time.current.change(usec: 0)

        { 85 => nil, 95 => /too long ago/, -25 => nil, -35 => /in the future/ }.each do |age, refusal|
          travel_to(now) { userinfo(granted, iat: now.to_i - age) }

          refusal ? assert_match(refusal, refused_for, "a proof #{age} seconds old") : assert_response(:success, "a proof #{age} seconds old")
        end
      end

      test "a proof with no jti, or the hash of another token, is refused" do
        granted = bound_token

        userinfo(granted, jti: nil)
        assert_match(/must carry a jti/, refused_for)

        userinfo(granted, ath: Proof.digest("another token"))
        assert_match(/another token/, refused_for)
      end

      test "a refused proof names the accepted algorithms at a resource, and answers 400 at the token endpoint" do
        userinfo(bound_token, htm: "POST")

        assert_response :unauthorized
        assert_match(/\ADPoP .*error="invalid_dpop_proof"/, refused_for)
        assert_match %(algs="#{Proof::ALGORITHMS.join(" ")}"), refused_for
        assert_nil response.headers["DPoP-Nonce"]

        code = authorized_code(actor: @actor, registration: @registration, scope: "openid")
        answer = redeem(code, with_dpop(method: :get, url: "#{@origin}/token"))

        assert_response :bad_request
        assert_equal "invalid_dpop_proof", answer["error"]
        assert_nil response.headers["DPoP-Nonce"]
      end

      test "a proof may use these algorithms and no other" do
        assert_equal %w[ES256 ES384 ES512 ML-DSA-65 PS256 PS384 PS512 RS256], Proof::ALGORITHMS.sort

        key = OpenSSL::PKey::RSA.new(2048)
        proof = JWT.encode({ "jti" => SecureRandom.uuid, "htm" => "POST", "htu" => "#{@origin}/token", "iat" => Time.current.to_i },
                           key, "RS384", { "typ" => Proof::TYPE, "jwk" => dpop_jwk(key) })
        code = authorized_code(actor: @actor, registration: @registration, scope: "openid")

        assert_match(/RS384 is not an algorithm/, redeem(code, { "HTTP_DPOP" => proof })["error_description"])
      end

      test "a proof carrying a private key is refused" do
        code = authorized_code(actor: @actor, registration: @registration)
        private_jwk = JWT::JWK.new(dpop_key).export(include_private: true)

        held = JWT.encode(
          { "jti" => SecureRandom.uuid, "htm" => "POST", "htu" => "#{@origin}/token", "iat" => Time.current.to_i },
          dpop_key, "ES256",
          { "typ" => Proof::TYPE, "jwk" => private_jwk }
        )

        answer = redeem(code, "HTTP_DPOP" => held)

        assert_equal "invalid_dpop_proof", answer["error"]
        assert_match(/must be public/, answer["error_description"])
      end

      test "a proof signed with a shared secret is refused" do
        code = authorized_code(actor: @actor, registration: @registration)

        held = JWT.encode(
          { "jti" => SecureRandom.uuid, "htm" => "POST", "htu" => "#{@origin}/token", "iat" => Time.current.to_i },
          "a shared secret", "HS256",
          { "typ" => Proof::TYPE, "jwk" => { "kty" => "oct", "k" => "YSBzaGFyZWQgc2VjcmV0" } }
        )

        answer = redeem(code, "HTTP_DPOP" => held)

        assert_equal "invalid_dpop_proof", answer["error"]
      end

      test "an unsigned proof is refused" do
        code = authorized_code(actor: @actor, registration: @registration)

        held = JWT.encode(
          { "jti" => SecureRandom.uuid, "htm" => "POST", "htu" => "#{@origin}/token", "iat" => Time.current.to_i },
          nil, "none",
          { "typ" => Proof::TYPE, "jwk" => dpop_jwk }
        )

        answer = redeem(code, "HTTP_DPOP" => held)

        assert_equal "invalid_dpop_proof", answer["error"]
      end

      test "a proof typed as something other than a proof is refused" do
        code = authorized_code(actor: @actor, registration: @registration)

        held = JWT.encode(
          { "jti" => SecureRandom.uuid, "htm" => "POST", "htu" => "#{@origin}/token", "iat" => Time.current.to_i },
          dpop_key, "ES256",
          { "typ" => "JWT", "jwk" => dpop_jwk }
        )

        answer = redeem(code, "HTTP_DPOP" => held)

        assert_equal "invalid_dpop_proof", answer["error"]
        assert_match(/typed/, answer["error_description"])
      end

      test "two proofs on one request are refused" do
        code = authorized_code(actor: @actor, registration: @registration)
        one = dpop_proof(method: :post, url: "#{@origin}/token")
        two = dpop_proof(method: :post, url: "#{@origin}/token")

        answer = redeem(code, "HTTP_DPOP" => "#{one},#{two}")

        assert_equal "invalid_dpop_proof", answer["error"]
        assert_match(/exactly one/, answer["error_description"])
      end

      test "a refresh token issued to a bound grant stays bound to the same key" do
        granted = bound_token
        stranger = OpenSSL::PKey::EC.generate("prime256v1")

        refused = refresh(granted["refresh_token"], key: stranger)

        assert_equal "invalid_dpop_proof", refused["error"]

        held = refresh(granted["refresh_token"])

        assert_equal "DPoP", held["token_type"]
        assert_equal dpop_jkt, claims_in(held["access_token"]).dig("cnf", "jkt")
      end

      test "a sign-in that was a bearer moves to a key when its refresh token is spent with a proof" do
        code = authorized_code(actor: @actor, registration: @registration, scope: "openid offline_access")
        bearer = redeem(code, {})
        assert_equal "Bearer", bearer["token_type"]

        moved = refresh(bearer["refresh_token"])

        assert_equal "DPoP", moved["token_type"]
        assert_equal dpop_jkt, claims_in(moved["access_token"]).dig("cnf", "jkt")

        stolen = token(grant_type: "refresh_token", refresh_token: moved["refresh_token"],
                       client_id: @registration["client_id"], client_secret: @registration["client_secret"])

        assert_equal "invalid_dpop_proof", stolen["error"]
      end

      test "a proof signed by a short RSA key is refused" do
        short = OpenSSL::PKey::RSA.generate(1024)
        encoded = ->(value) { Base64.urlsafe_encode64(JSON.generate(value), padding: false) }
        signing = [
          encoded.({ "alg" => "RS256", "typ" => Proof::TYPE, "jwk" => JWT::JWK.new(short).export }),
          encoded.({ "jti" => SecureRandom.uuid, "htm" => "POST", "htu" => "#{@origin}/token", "iat" => Time.current.to_i })
        ].join(".")
        proof = "#{signing}.#{Base64.urlsafe_encode64(short.sign('SHA256', signing), padding: false)}"

        answer = redeem(authorized_code(actor: @actor, registration: @registration), "HTTP_DPOP" => proof)

        assert_equal "invalid_dpop_proof", answer["error"]
        assert_match "at least 2048 bits", answer["error_description"]
      end

      test "a refresh token issued to a bound grant is refused with no proof at all" do
        granted = bound_token

        answer = token(
          grant_type: "refresh_token",
          refresh_token: granted["refresh_token"],
          client_id: @registration["client_id"],
          client_secret: @registration["client_secret"]
        )

        assert_equal "invalid_dpop_proof", answer["error"]
      end

      test "a code bound at the authorize endpoint may only be redeemed with that key" do
        sign_in_as(@actor)
        authorize(client_id: @registration["client_id"], dpop_jkt: dpop_jkt)
        consent! if awaiting_consent?

        code = code_from
        stranger = OpenSSL::PKey::EC.generate("prime256v1")

        refused = redeem(code, with_dpop(method: :post, url: "#{@origin}/token", key: stranger))

        assert_equal "invalid_dpop_proof", refused["error"]
        assert_match(/held to a key/, refused["error_description"])
      end

      test "a client that binds its tokens is refused a token with no proof" do
        held = register(@tenant, dpop_bound_access_tokens: true)

        assert_equal true, held["dpop_bound_access_tokens"]

        code = authorized_code(actor: @actor, registration: held)

        answer = token(
          grant_type: "authorization_code",
          code: code,
          redirect_uri: OidcFlow::REDIRECT_URI,
          code_verifier: verifier,
          client_id: held["client_id"],
          client_secret: held["client_secret"]
        )

        assert_equal "invalid_dpop_proof", answer["error"]
      end

      test "introspection says a token is held to a key" do
        granted = bound_token

        post "/introspect",
             params: { token: granted["access_token"] },
             headers: {
               "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials(
                 @registration["client_id"], @registration["client_secret"]
               )
             }

        held = JSON.parse(response.body)

        assert_equal "DPoP", held["token_type"]
        assert_equal dpop_jkt, held.dig("cnf", "jkt")
      end

      test "the manage API takes a bound token" do
        within { @actor.grant!([ Scopes::MANAGE ]) }
        enable_otp(@actor)

        @registration = { "client_id" => manager.client_id, "client_secret" => nil }

        granted = bound_token(scope: "openid #{Scopes::MANAGE}", resource: "#{@origin}/manage")

        post "/manage/graphql",
             params: { query: "{ viewer { nickname } }" }.to_json,
             headers: {
               "CONTENT_TYPE" => "application/json",
               "Authorization" => "DPoP #{granted['access_token']}"
             }.merge(
               with_dpop(method: :post, url: "#{@origin}/manage/graphql", access_token: granted["access_token"])
             )

        assert_response :success
        assert_equal @actor.nickname, JSON.parse(response.body).dig("data", "viewer", "nickname")
      end

      private

        def userinfo(granted, **claims)
          get "/userinfo",
              headers: { "Authorization" => "DPoP #{granted['access_token']}" }
                .merge(with_dpop(method: :get, url: "#{@origin}/userinfo", access_token: granted["access_token"], **claims))
        end

        def refused_for
          response.headers["WWW-Authenticate"].to_s
        end

        def manager
          @manager ||= create_client(
            @tenant,
            allowed_scopes: "openid profile email #{Scopes::MANAGE}",
            approved_at: Time.current,
            grant_types: [ "authorization_code", "refresh_token" ]
          )
        end

        def bound_token(scope: "openid profile email offline_access", resource: nil)
          code = authorized_code(actor: @actor, registration: @registration, scope: scope, resource: resource)

          redeem(code, with_dpop(method: :post, url: "#{@origin}/token"))
        end

        def redeem(code, headers)
          post "/token",
               params: URI.encode_www_form(
                 grant_type: "authorization_code",
                 code: code,
                 redirect_uri: OidcFlow::REDIRECT_URI,
                 code_verifier: verifier,
                 client_id: @registration["client_id"],
                 client_secret: @registration["client_secret"]
               ),
               headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }.merge(headers)

          JSON.parse(response.body)
        end

        def refresh(secret, key: dpop_key)
          post "/token",
               params: URI.encode_www_form(
                 grant_type: "refresh_token",
                 refresh_token: secret,
                 client_id: @registration["client_id"],
                 client_secret: @registration["client_secret"]
               ),
               headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }.merge(
                 with_dpop(method: :post, url: "#{@origin}/token", key: key)
               )

          JSON.parse(response.body)
        end
    end
  end
end
