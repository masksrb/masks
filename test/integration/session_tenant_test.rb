module Masks
  module Server
    require "test_helper"

    class SessionTenantTest < ActionDispatch::IntegrationTest
      test "a session cookie carried from one tenant's host to another's starts over there, so it cannot admit an unpushed request" do
        bravo = other_tenant
        shared_id = "bravo-pushy-#{SecureRandom.hex(4)}"

        create_client(bravo, client_id: shared_id, name: "Bravo pushy", approved_at: Time.current, allowed_scopes: "openid profile email",
                             require_pushed_authorization_requests: true)
        create_client(@tenant, client_id: shared_id, name: "Alpha twin", approved_at: Time.current, allowed_scopes: "openid profile email")

        host! host_for(@tenant)
        authorize(client_id: shared_id, state: "s1")
        jar = response.headers["Set-Cookie"].to_s[/_[a-z]+_session=[^;]+/]
        assert jar.present?

        reset!
        host! host_for(bravo)
        query = { response_type: "code", client_id: shared_id, redirect_uri: OidcFlow::REDIRECT_URI,
                  scope: "openid profile email", code_challenge: challenge, code_challenge_method: "S256", state: "s1" }
        get "/authorize?#{URI.encode_www_form(query)}", headers: { "HTTP_COOKIE" => jar }

        assert_response :redirect
        assert_equal "invalid_request", redirected["error"], "another tenant's session cookie admitted an unpushed request"
      end

      test "a client that requires pushed requests refuses an unpushed one" do
        bravo = other_tenant
        shared_id = "bravo-pushy-#{SecureRandom.hex(4)}"
        create_client(bravo, client_id: shared_id, name: "Bravo pushy", approved_at: Time.current, allowed_scopes: "openid profile email",
                             require_pushed_authorization_requests: true)

        host! host_for(bravo)
        authorize(client_id: shared_id, state: "s1")

        assert_response :redirect
        assert_equal "invalid_request", redirected["error"]
      end

      test "a session cookie carried from one tenant's host to another's cannot admit an unsigned request" do
        bravo = other_tenant
        shared_id = "bravo-signed-#{SecureRandom.hex(4)}"

        create_client(bravo, client_id: shared_id, name: "Bravo signed", approved_at: Time.current, allowed_scopes: "openid profile email",
                             require_signed_request_object: true, jwks: { keys: [ JWT::JWK.new(OpenSSL::PKey::RSA.generate(2048)).export ] })
        create_client(@tenant, client_id: shared_id, name: "Alpha twin", approved_at: Time.current, allowed_scopes: "openid profile email")

        jar = tracked_on(@tenant, shared_id)

        reset!
        host! host_for(bravo)
        get "/authorize?#{URI.encode_www_form(unpushed(shared_id))}", headers: { "HTTP_COOKIE" => jar }

        assert_response :redirect
        assert_equal "invalid_request", redirected["error"], "another tenant's session cookie admitted an unsigned request"
      end

      test "a session that holds a request and names no tenant starts over" do
        shared_id = "alpha-pushy-#{SecureRandom.hex(4)}"
        client = create_client(@tenant, client_id: shared_id, name: "Alpha pushy", approved_at: Time.current, allowed_scopes: "openid profile email")

        jar = tracked_on(@tenant, shared_id)
        within { client.update!(require_pushed_authorization_requests: true) }

        reset!
        host! host_for(@tenant)
        get "/authorize?#{URI.encode_www_form(unpushed(shared_id))}", headers: { "HTTP_COOKIE" => unmarked(jar) }

        assert_response :redirect
        assert_equal "invalid_request", redirected["error"], "a session that names no tenant admitted an unpushed request"
      end

      private
        def tracked_on(tenant, client_id)
          host! host_for(tenant)
          authorize(client_id: client_id, state: "s1")
          response.headers["Set-Cookie"].to_s[/_[a-z]+_session=[^;]+/].tap { |jar| assert jar.present? }
        end

        def unpushed(client_id)
          { response_type: "code", client_id: client_id, redirect_uri: OidcFlow::REDIRECT_URI,
            scope: "openid profile email", code_challenge: challenge, code_challenge_method: "S256", state: "s1" }
        end

        def unmarked(jar)
          name, = jar.split("=", 2)
          request = ActionDispatch::Request.new(::Rails.application.env_config.merge("HTTP_COOKIE" => jar))
          held = request.cookie_jar.encrypted[name]
          assert held&.key?(ApplicationController::SESSION_TENANT), "the session names its tenant"

          request.cookie_jar.encrypted[name] = { value: held.except(ApplicationController::SESSION_TENANT) }
          "#{name}=#{Rack::Utils.escape(request.cookie_jar[name])}"
        end
    end
  end
end
