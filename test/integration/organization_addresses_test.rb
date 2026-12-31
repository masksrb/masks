module Masks
  module Server
    require "test_helper"

    class OrganizationAddressesTest < ActionDispatch::IntegrationTest
      RESOURCE = "https://{organization}.app.test/mcp".freeze
      CALLBACK = "https://{organization}.app.test/auth/callback".freeze
      RETURN_TO = "https://acme.app.test/auth/handshake/callback".freeze
      SCOPE = "openid profile email offline_access things:read".freeze

      setup do
        @owner = create_actor(nickname: "owner", scopes: Scopes.join(Scopes::STANDARD + [ Scopes::HANDSHAKE, "things:read" ]))
        @ada = create_actor(nickname: "ada", email: "ada@probe.example.com", scopes: SCOPE)
        @acme = within { Organization.create!(key: "acme", name: "Acme") }
        @globex = within { Organization.create!(key: "globex", name: "Globex") }
        within { @acme.memberships.create!(actor: @ada, role: "owner") }
        host! host_for(@tenant)
      end

      def at(key, path = "/mcp")
        "https://#{key}.app.test#{path}"
      end

      def connect(resource: RESOURCE, redirect_uris: [ CALLBACK ], return_to: RETURN_TO, **overrides)
        query = { client_name: "Things", resource: resource, scope: SCOPE, return_to: return_to, state: "s" }
          .merge(overrides).compact.to_a
        Array(redirect_uris).each { |uri| query << [ "redirect_uris", uri ] }

        get "/handshake?#{URI.encode_www_form(query)}"
      end

      def connected!
        sign_in_as(@owner)
        connect
        approve_handshake

        post "/register",
             params: { client_name: "Things" }.to_json,
             headers: { "CONTENT_TYPE" => "application/json",
                        "HTTP_AUTHORIZATION" => "Bearer #{redirected['initial_access_token']}" }

        registration = JSON.parse(response.body)
        reset!
        host! host_for(@tenant)
        registration
      end

      def ask(client, key, as: @ada, **params)
        sign_in_as(as)
        authorize(client_id: client["client_id"], scope: SCOPE, resource: at(key), **params)
        consent! if awaiting_consent?
      end

      def tokens(client, redirect_uri:, **params)
        token(grant_type: "authorization_code", code: code_from, redirect_uri: redirect_uri, code_verifier: verifier,
              client_id: client["client_id"], client_secret: client["client_secret"], **params)
      end

      test "one connection names a pattern, and only an organization's address fills it" do
        connected!

        client = within { Client.approved.find_by!(name: "Things") }

        within do
          assert_equal [ RESOURCE ], client.resources
          assert client.redirect_uri?(at("acme", "/auth/callback"))
          assert client.redirect_uri?(at("globex", "/auth/callback"))

          [
            at("nobody", "/auth/callback"),
            at("acme", "/auth/callback/more"),
            at("acme", "/auth/callback?next=1"),
            "https://acme.evil.test/auth/callback",
            "https://acme.app.test.evil.test/auth/callback",
            "https://acme.evil.test/.app.test/auth/callback",
            "https://evil.test/acme.app.test/auth/callback",
            "https://acme.globex.app.test/auth/callback",
            "https://ACME.app.test/auth/callback",
            "http://acme.app.test/auth/callback",
            CALLBACK
          ].each { |address| assert_not client.redirect_uri?(address), address }

          assert_equal @acme, Addressing.served(at("acme"))
          assert_nil Addressing.served(at("nobody"))
          assert_nil Addressing.served(at("acme", "/other"))
        end
      end

      test "an archived organization's address stops matching" do
        connected!
        within { @globex.archive! }

        within { assert_nil Addressing.served(at("globex")) }
      end

      test "a pattern is the whole first label of the host, once, or the connection is refused" do
        sign_in_as(@owner)

        [
          "https://app.{organization}.test/mcp",
          "https://{organization}.{organization}.test/mcp",
          "https://x{organization}.app.test/mcp",
          "https://app.test/{organization}/mcp",
          "https://{organisation}.app.test/mcp",
          "https://{organization}/mcp"
        ].each do |resource|
          connect(resource: resource)

          assert_no_match(/name="hid"/, response.body, resource)
        end
      end

      test "a pattern connection returns only to an address an organization holds" do
        sign_in_as(@owner)

        connect(return_to: "https://nobody.app.test/auth/handshake/callback")
        assert_no_match(/name="hid"/, response.body)

        connect(return_to: "https://acme.elsewhere.test/auth/handshake/callback")
        assert_no_match(/name="hid"/, response.body)

        connect(return_to: "https://{organization}.app.test/auth/handshake/callback")
        assert_no_match(/name="hid"/, response.body)

        connect
        assert_match(/name="hid"/, response.body)
        assert_match(/covers all of them/, response.body)
      end

      test "a client that registers itself may not hold a pattern" do
        registration = register(redirect_uris: [ CALLBACK ])

        assert_equal 400, response.status, registration.inspect
        within { assert_empty Client.where(Dialect.includes_like("clients.redirect_uris"), "%{organization}%") }
      end

      test "a sign-in at an organization's address names the organization without asking for it" do
        client = connected!

        ask(client, "acme", redirect_uri: at("acme", "/auth/callback"))
        body = tokens(client, redirect_uri: at("acme", "/auth/callback"))
        access = claims_in(body["access_token"])

        assert_equal at("acme"), access["aud"]
        assert_equal({ "key" => "acme", "role" => "owner" }, access["org"].slice("key", "role"))
        assert_equal "acme", claims_in(body["id_token"]).dig("org", "key")
      end

      test "somebody who is not a member is refused at an organization's address" do
        client = connected!

        ask(client, "globex", redirect_uri: at("globex", "/auth/callback"))

        assert_equal "access_denied", redirected["error"]
        assert_nil code_from
      end

      test "an agent that registers itself and sends only the resource gets the organization" do
        connected!
        agent = register(scope: SCOPE)

        ask(agent, "acme")
        access = claims_in(tokens(agent, redirect_uri: OidcFlow::REDIRECT_URI)["access_token"])

        assert_equal at("acme"), access["aud"]
        assert_equal "acme", access.dig("org", "key")

        reset!
        host! host_for(@tenant)
        ask(agent, "globex")

        assert_match %r{/authorize/refused}, response.location
        assert_nil code_from
      end

      test "a request that names another organization, or two organizations' addresses, is refused" do
        connected!
        agent = register(scope: SCOPE)
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        ask(agent, "acme", organization: "globex")
        assert_response :bad_request
        assert_match(/that resource belongs to acme, and the request names globex/, CGI.unescapeHTML(response.body))

        sign_in_as(@ada)
        authorize(client_id: agent["client_id"], scope: SCOPE, resource: [ at("acme"), at("globex") ])
        assert_response :bad_request
        assert_match(/one token is for one organization/, CGI.unescapeHTML(response.body))
      end

      test "a code for one organization's address makes no token for another's" do
        connected!
        agent = register(scope: SCOPE)
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        ask(agent, "acme")
        refused = tokens(agent, redirect_uri: OidcFlow::REDIRECT_URI, resource: at("globex"))

        assert_equal "invalid_target", refused["error"]
      end

      test "a member who is removed cannot refresh, and a refresh cannot move to another organization" do
        connected!
        agent = register(scope: SCOPE)
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        ask(agent, "acme")
        held = tokens(agent, redirect_uri: OidcFlow::REDIRECT_URI)

        moved = token(grant_type: "refresh_token", refresh_token: held["refresh_token"], client_id: agent["client_id"],
                      client_secret: agent["client_secret"], resource: at("globex"))
        assert_equal "invalid_target", moved["error"]

        within { @acme.memberships.find_by!(actor: @ada).delete }

        gone = token(grant_type: "refresh_token", refresh_token: held["refresh_token"], client_id: agent["client_id"],
                     client_secret: agent["client_secret"])
        assert_equal "invalid_grant", gone["error"]
      end

      test "an address no organization holds is nobody's resource" do
        connected!
        agent = register(scope: SCOPE)

        sign_in_as(@ada)
        authorize(client_id: agent["client_id"], scope: SCOPE, resource: at("nobody"))

        assert_response :bad_request
        assert_match(/no app on this server is registered for/, CGI.unescapeHTML(response.body))
      end
    end
  end
end
