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
    end
  end
end
