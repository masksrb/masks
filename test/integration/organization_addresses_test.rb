module Masks
  module Server
    require "test_helper"
    require_relative "../support/dpop"

    class OrganizationAddressesTest < ActionDispatch::IntegrationTest
      include ActiveJob::TestHelper
      include DpopProofs

      LOGOUT = "https://{organization}.app.test/logout/backchannel".freeze
      RESOURCE = "https://{organization}.app.test/mcp".freeze
      ABOVE = "https://app.test/mcp".freeze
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

      def connected!(**overrides)
        sign_in_as(@owner)
        connect(**overrides)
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
          "https://{org}.app.test/mcp",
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

      test "a pattern connection may also name the address above it, the front door" do
        sign_in_as(@owner)

        connect(return_to: "https://app.test/auth/handshake/callback", redirect_uris: [ CALLBACK, "https://app.test/auth/callback" ])
        assert_match(/name="hid"/, response.body)
        assert_match(%r{also signs people in at https://app\.test,}, response.body)

        connect
        assert_no_match(/also signs people in/, response.body)

        connect(redirect_uris: [ CALLBACK, "https://test/auth/callback" ])
        assert_no_match(/name="hid"/, response.body)

        connect(redirect_uris: [ CALLBACK, "https://other.test/auth/callback" ])
        assert_no_match(/name="hid"/, response.body)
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

      def above_all(agent, as: @ada)
        sign_in_as(as)
        authorize(client_id: agent["client_id"], scope: SCOPE, resource: ABOVE)
        consent! if awaiting_consent?

        tokens(agent, redirect_uri: OidcFlow::REDIRECT_URI)
      end

      def reach(agent, held, key)
        token(grant_type: "refresh_token", refresh_token: held["refresh_token"], client_id: agent["client_id"],
              client_secret: agent["client_secret"], resource: at(key))
      end

      test "a grant made at the address above the organizations reaches each organization its person belongs to" do
        connected!
        agent = register(scope: SCOPE)
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        held = above_all(agent)

        assert_equal ABOVE, claims_in(held["access_token"])["aud"]
        assert_nil claims_in(held["access_token"])["org"]

        first = reach(agent, held, "acme")

        assert_equal at("acme"), claims_in(first["access_token"])["aud"]
        assert_equal "acme", claims_in(first["access_token"]).dig("org", "key")
        assert_equal "owner", claims_in(first["access_token"]).dig("org", "role")

        second = reach(agent, first, "globex")

        assert_equal at("globex"), claims_in(second["access_token"])["aud"]
        assert_equal "globex", claims_in(second["access_token"]).dig("org", "key")
      end

      test "a grant made above the organizations reaches no organization its person is outside, and keeps its refresh token" do
        connected!
        agent = register(scope: SCOPE)

        held = above_all(agent)
        refused = reach(agent, held, "globex")

        assert_equal "invalid_target", refused["error"]
        assert_match(/not a member of Globex/, refused["error_description"])

        within { @globex.memberships.create!(actor: @ada, role: "member") }

        assert_equal "globex", claims_in(reach(agent, held, "globex")["access_token"]).dig("org", "key")
      end

      test "a grant made above the organizations stops reaching one when its person is removed" do
        connected!
        agent = register(scope: SCOPE)

        held = reach(agent, above_all(agent), "acme")
        within { @acme.memberships.find_by!(actor: @ada).delete }

        assert_equal "invalid_target", reach(agent, held, "acme")["error"]
      end

      test "a grant made above the organizations reaches one organization in a token, and no organization with sign-in rules of its own" do
        connected!
        agent = register(scope: SCOPE)
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        held = above_all(agent)
        both = token(grant_type: "refresh_token", refresh_token: held["refresh_token"], client_id: agent["client_id"],
                     client_secret: agent["client_secret"], resource: [ at("acme"), at("globex") ])

        assert_equal "invalid_target", both["error"]

        within { @acme.update!(sign_in_policy: SignInPolicy.create!(key: "acme-rules", name: "Acme rules")) }
        ruled = reach(agent, held, "acme")

        assert_equal "invalid_target", ruled["error"]
        assert_match(/sign-in rules of its own/, ruled["error_description"])
      end

      test "a grant made at one organization's address reaches no other, even with the address above them beside it" do
        connected!
        agent = register(scope: SCOPE)
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        sign_in_as(@ada)
        authorize(client_id: agent["client_id"], scope: SCOPE, resource: [ at("acme"), ABOVE ])
        consent! if awaiting_consent?
        held = tokens(agent, redirect_uri: OidcFlow::REDIRECT_URI)

        assert_equal "invalid_target", reach(agent, held, "globex")["error"]
      end

      test "an address above no connection's organizations is nobody's resource" do
        connected!
        agent = register(scope: SCOPE)

        sign_in_as(@ada)
        authorize(client_id: agent["client_id"], scope: SCOPE, resource: "https://other.test/mcp")

        assert_response :bad_request
      end

      test "an address no organization holds is nobody's resource" do
        connected!
        agent = register(scope: SCOPE)

        sign_in_as(@ada)
        authorize(client_id: agent["client_id"], scope: SCOPE, resource: at("nobody"))

        assert_response :bad_request
        assert_match(/no app on this server is registered for/, CGI.unescapeHTML(response.body))
      end
      test "a device signed in at an organization's address names the organization" do
        connected!
        device = register(scope: SCOPE, grant_types: [ "authorization_code", "refresh_token", DeviceGrant::GRANT_TYPE ])

        held = device_code(device, "acme")
        sign_in_as(@ada)
        get "/device?#{URI.encode_www_form(user_code: held['user_code'])}"
        consent! if awaiting_consent?
        travel DeviceGrant::INTERVAL.seconds + 1.second

        answer = token(grant_type: DeviceGrant::GRANT_TYPE, device_code: held["device_code"],
                       client_id: device["client_id"], client_secret: device["client_secret"])

        assert_equal at("acme"), claims_in(answer["access_token"])["aud"]
        assert_equal "acme", claims_in(answer["access_token"]).dig("org", "key")
      end

      test "a device gets nothing at the address of an organization its approver is not in" do
        connected!
        device = register(scope: SCOPE, grant_types: [ "authorization_code", "refresh_token", DeviceGrant::GRANT_TYPE ])

        held = device_code(device, "globex")
        sign_in_as(@ada)
        get "/device?#{URI.encode_www_form(user_code: held['user_code'])}"
        consent! if awaiting_consent?
        travel DeviceGrant::INTERVAL.seconds + 1.second

        answer = token(grant_type: DeviceGrant::GRANT_TYPE, device_code: held["device_code"],
                       client_id: device["client_id"], client_secret: device["client_secret"])

        assert_nil answer["access_token"], answer.inspect
        assert_includes %w[access_denied authorization_pending], answer["error"]
      end

      test "an exchange keeps the organization of its subject token and reaches no other" do
        connected!
        agent = register(scope: SCOPE, grant_types: [ "authorization_code", "refresh_token", Exchange::GRANT_TYPE ])
        within { @globex.memberships.create!(actor: @ada, role: "member") }

        ask(agent, "acme")
        held = tokens(agent, redirect_uri: OidcFlow::REDIRECT_URI)

        trade = lambda do |**params|
          token(grant_type: Exchange::GRANT_TYPE, subject_token: held["access_token"],
                subject_token_type: Exchange::ACCESS_TOKEN, client_id: agent["client_id"],
                client_secret: agent["client_secret"], **params)
        end

        kept = trade.call(scope: "things:read")

        assert_equal at("acme"), claims_in(kept["access_token"])["aud"]
        assert_equal "acme", claims_in(kept["access_token"]).dig("org", "key")
        assert_equal "invalid_target", trade.call(resource: at("globex"))["error"]
        assert_equal "invalid_target", trade.call(resource: RESOURCE)["error"]
      end

      test "a machine is enrolled for one organization's address and signs in only there" do
        app = connected_with_a_namespace!

        post "/enrollments", params: { client_id: app["client_id"], client_secret: app["client_secret"], scope: "things:read" }
        assert_response :bad_request
        assert_match(/resource is required/, response.body)

        [ at("nobody"), RESOURCE, "https://acme.evil.test/mcp" ].each do |resource|
          post "/enrollments", params: { client_id: app["client_id"], client_secret: app["client_secret"],
                                         scope: "things:read", resource: resource }
          assert_response :bad_request, resource
        end

        machine = enrolled(app, "acme")

        within { assert_equal [ at("acme") ], Client.find_by!(client_id: machine["client_id"]).resources }

        granted = machine_token(machine)

        assert_equal at("acme"), claims_in(granted["access_token"])["aud"]
        assert_nil claims_in(granted["access_token"])["org"]
        assert_equal "invalid_target", machine_token(machine, resource: at("globex"))["error"]
        assert_equal "invalid_target", machine_token(machine, resource: RESOURCE)["error"]
      end

      test "a machine signs in nowhere once its organization is archived" do
        app = connected_with_a_namespace!
        machine = enrolled(app, "acme")

        within { @acme.archive! }

        assert_equal "invalid_target", machine_token(machine)["error"]
      end

      test "the app itself gets no token of its own for an organization's address" do
        app = connected!
        within do
          client = Client.find_by!(client_id: app["client_id"])
          client.update_columns(grant_types: client.grant_types + [ Client::CLIENT_CREDENTIALS ])
        end

        refused = token(grant_type: Client::CLIENT_CREDENTIALS, client_id: app["client_id"],
                        client_secret: app["client_secret"], scope: "things:read", resource: at("acme"))

        assert_equal "invalid_target", refused["error"]
      end

      test "signing out tells the app at each organization the session signed in to" do
        app = connected!(backchannel_logout_uri: LOGOUT)
        within { @globex.memberships.create!(actor: @ada, role: "member") }
        within { Organization.create!(key: "initech", name: "Initech").memberships.create!(actor: @ada, role: "member") }

        ask(app, "acme", redirect_uri: at("acme", "/auth/callback"))
        tokens(app, redirect_uri: at("acme", "/auth/callback"))
        authorize(client_id: app["client_id"], scope: SCOPE, resource: at("globex"), redirect_uri: at("globex", "/auth/callback"))
        consent! if awaiting_consent?
        tokens(app, redirect_uri: at("globex", "/auth/callback"))

        told = []
        stub_request(:post, %r{\Ahttps://[a-z]+\.app\.test/logout/backchannel\z}).to_return do |request|
          told << request.uri.host
          { status: 200 }
        end

        perform_enqueued_jobs { delete "/login" }

        assert_equal %w[acme.app.test globex.app.test], told.sort
      end

      test "signing out also tells the address above the organizations when the session signed in there" do
        app = connected!(backchannel_logout_uri: LOGOUT, redirect_uris: [ CALLBACK, "https://app.test/auth/callback" ])

        sign_in_as(@ada)
        authorize(client_id: app["client_id"], scope: "openid", redirect_uri: "https://app.test/auth/callback")
        consent! if awaiting_consent?
        tokens(app, redirect_uri: "https://app.test/auth/callback")

        told = []
        stub_request(:post, %r{\Ahttps://[a-z.]*app\.test/logout/backchannel\z}).to_return do |request|
          told << request.uri.host
          { status: 200 }
        end

        perform_enqueued_jobs { delete "/login" }

        assert_equal %w[app.test], told
      end

      test "a connection with no address above its organizations tells nobody there" do
        app = connected!(backchannel_logout_uri: LOGOUT)

        within do
          client = Client.find_by!(client_id: app["client_id"])

          assert_nil client.logout_address(above: true)
          assert_equal "https://acme.app.test/logout/backchannel", client.logout_address("acme")
        end
      end

      test "a logout address may hold the pattern only as the first label of the app's own host" do
        sign_in_as(@owner)

        connect(backchannel_logout_uri: "https://{organization}.elsewhere.test/logout/backchannel")
        assert_no_match(/name="hid"/, response.body)

        connect(backchannel_logout_uri: "https://app.test/{organization}/logout")
        assert_no_match(/name="hid"/, response.body)

        connect(backchannel_logout_uri: LOGOUT)
        assert_match(/name="hid"/, response.body)
      end

      private

        def connected_with_a_namespace!
          @owner = create_actor(nickname: "manager", email: "manager@probe.example.com",
                                scopes: Scopes.join(Scopes::STANDARD + [ Scopes::MANAGE ]))

          connected!(scope: "#{SCOPE} things:")
        end

        def device_code(device, key)
          post "/device_authorization", params: { client_id: device["client_id"], client_secret: device["client_secret"],
                                                  scope: SCOPE, resource: at(key) }
          assert_response :success

          JSON.parse(response.body)
        end

        def machine_key
          @machine_key ||= OpenSSL::PKey::EC.generate("prime256v1")
        end

        def enrolled(app, key)
          post "/enrollments", params: { client_id: app["client_id"], client_secret: app["client_secret"],
                                         scope: "things:read", resource: at(key) }
          assert_response :created

          post "/register",
               params: { client_name: "nas", jwks: { "keys" => [ JWT::JWK.new(machine_key, kid: "machine").export.transform_keys(&:to_s) ] } }.to_json,
               headers: { "CONTENT_TYPE" => "application/json",
                          "HTTP_AUTHORIZATION" => "Bearer #{JSON.parse(response.body)['initial_access_token']}" }
          assert_response :created

          JSON.parse(response.body)
        end

        def machine_token(machine, **params)
          now = Time.current.to_i
          assertion = JWT.encode({ "iss" => machine["client_id"], "sub" => machine["client_id"], "aud" => origin_for(@tenant),
                                   "iat" => now, "exp" => now + 60, "jti" => SecureRandom.uuid }, machine_key, "ES256", { kid: "machine" })

          post "/token",
               params: { grant_type: Client::CLIENT_CREDENTIALS, client_assertion_type: ClientAssertion::TYPE,
                         client_assertion: assertion, **params },
               headers: with_dpop(method: "POST", url: "#{origin_for(@tenant)}/token")

          JSON.parse(response.body)
        end
    end
  end
end
