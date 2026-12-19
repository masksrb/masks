module Masks
  module Server
    require "test_helper"

    class ProfileFieldsTest < ActionDispatch::IntegrationTest
      APP = "https://dash.example.com".freeze

      setup do
        host! host_for(@tenant)
        ::Rails.cache.clear

        @actor = create_actor(nickname: "ada", email: "ada@example.com", name: "Ada")
        within do
          ProfileField.create!(key: "department", name: "Department")
          ProfileField.create!(key: "badges", name: "Badges", multiple: true)
          ProfileField.create!(key: "desk", name: "Desk", self_service: true)
          @actor.fill_profile("department" => "Research", "badges" => %w[north south], "desk" => "4")
          @actor.save!
          Group.create!(key: "staff", name: "Staff").add!(@actor)
        end
        @client = create_client(@tenant, approved_at: Time.current, allowed_scopes: "openid profile email")
      end

      def release(client = @client, **names)
        within { client.update!(released_fields: names.stringify_keys) }
      end

      def refusals(client = @client, names)
        within { client.tap { |held| held.released_fields = names }.then { |held| held.valid? ? [] : held.errors.full_messages } }
      end

      def id_token(tokens)
        claims_in(tokens["id_token"])
      end

      def signed_in(scope: "openid")
        code = authorized_code(actor: @actor, registration: { "client_id" => @client.client_id }, scope: scope)

        token(grant_type: "authorization_code", code: code, redirect_uri: OidcFlow::REDIRECT_URI,
              code_verifier: verifier, client_id: @client.client_id).tap { |held| assert held["id_token"], held.to_s }
      end

      def userinfo(tokens)
        get "/userinfo", headers: { "HTTP_AUTHORIZATION" => "Bearer #{tokens['access_token']}" }
        JSON.parse(response.body)
      end

      def proxied(**attributes)
        within do
          Client.create!(client_id: SecureRandom.uuid, name: "Dash", protocol: Client::FORWARD,
                         redirect_uris: [ "#{APP}#{Client::FORWARD_CALLBACK}" ], grant_types: [], response_types: [],
                         token_endpoint_auth_method: "none", approved_at: Time.current, **attributes)
        end
      end

      def forwarded(identifier: nil, secret: nil, **headers)
        headers = { "X-Forwarded-Proto" => "https", "X-Forwarded-Host" => "dash.example.com", "X-Forwarded-Uri" => "/" }.merge(headers)
        headers["Authorization"] = ActionController::HttpAuthentication::Basic.encode_credentials(identifier, secret) if identifier

        get "/forward-auth", headers: headers
      end

      test "a client gets the fields it was given, under the names chosen for it" do
        release("dept" => "department", "https://example.com/badges" => "badges", "roles" => "groups")
        tokens = signed_in
        claims = id_token(tokens)
        info = userinfo(tokens)

        [ claims, info ].each do |held|
          assert_equal "Research", held["dept"]
          assert_equal %w[north south], held["https://example.com/badges"]
          assert_equal %w[staff], held["roles"]
          assert_nil held["desk"]
        end
      end

      test "a client that was given nothing gets nothing" do
        release(create_client(@tenant, name: "Other"), "dept" => "department")
        tokens = signed_in(scope: "openid profile")

        refute_includes id_token(tokens).to_json, "Research"
        refute_includes userinfo(tokens).to_json, "Research"
      end

      test "an empty field is left out of the claims" do
        within { @actor.tap { |actor| actor.fill_profile("department" => nil) }.save! }
        release("dept" => "department")

        refute id_token(signed_in).key?("dept")
      end

      test "a claim masks or a standard uses is refused" do
        %w[sub iss aud email groups org orgs identities masks:avatars sid tenant act scope updated_at].each do |name|
          assert refusals(@client, { name => "department" }).any?, name
        end

        assert refusals(@client, { "dept" => "nothing_here" }).any?
        assert refusals(@client, { "a b" => "department" }).any?
        assert_empty refusals(@client, { "dept" => "department" })
      end

      test "a header masks or a proxy relies on is refused" do
        client = proxied

        %w[Remote-User remote-groups Authorization Cookie Set-Cookie X-Forwarded-For X-Forwarded-User X-Original-URL X-Real-IP
           Host Connection Content-Length Proxy-Authorization Sec-Fetch-Site Location].each do |name|
          assert refusals(client, { name => "department" }).any?, name
        end

        [ "X_Dept", "X Dept", "X-Dept\r\nRemote-User", "dept:x" ].each { |name| assert refusals(client, { name => "department" }).any?, name.inspect }
        assert refusals(client, { "X-Dept" => "department", "x-dept" => "desk" }).any?
        assert_empty refusals(client, { "X-Dept" => "department" })
      end

      test "a proxy gets each header, and an empty one replaces a copy the browser sent" do
        client = proxied(app_passwords: true, forward_auth_rules: [ { "paths" => [ "/open" ], "outcome" => "open" } ])
        release(client, "X-Dept" => "department", "X-Badges" => "badges", "X-Roles" => "groups", "X-Desk" => "desk")
        within { @actor.tap { |actor| actor.fill_profile("desk" => nil) }.save! }
        secret = within { AppPassword.issue!(actor: @actor, client: client, name: "cli").secret }

        forwarded(identifier: "ada", secret: secret, "X-Desk" => "forged")

        assert_response :success
        assert_equal "Research", response.headers["X-Dept"]
        assert_equal "north,south", response.headers["X-Badges"]
        assert_equal "staff", response.headers["X-Roles"]
        assert_equal "", response.headers["X-Desk"]

        forwarded("X-Forwarded-Uri" => "/open", "X-Dept" => "forged")

        assert_response :success
        assert_equal "", response.headers["X-Dept"]
      end

      test "a person changes a field that says they may, and no other" do
        sign_in_as(@actor)
        get "/"

        assert_select "#profile-field-desk"
        assert_select "#profile-field-department", count: 0

        patch "/account/profile", params: { name: "Ada", nickname: "ada", fields: { desk: "12", department: "Board" } }

        held = within { @actor.reload.profile_values }
        assert_equal "12", held["desk"]
        assert_equal "Research", held["department"]
      end

      test "deleting a field takes its values and every use of it" do
        release("dept" => "department", "desk" => "desk")
        within { ProfileField.find_by!(key: "department").destroy! }

        assert_equal({ "desk" => "desk" }, within { @client.reload.released_fields })
        refute within { @actor.reload.profile_values.key?("department") }
      end

      test "a value that does not fit the field is refused" do
        within do
          [ [ "department", "a\nb" ], [ "department", "a" * 2000 ], [ "badges", [ "a,b" ] ], [ "department", %w[a b] ], [ "nope", "x" ] ].each do |key, value|
            @actor.reload.fill_profile(key => value)
            refute @actor.valid?, [ key, value ].inspect
          end
        end
      end

      test "another tenant has none of these fields" do
        assert_equal 0, Tenancy.switch(other_tenant) { ProfileField.count }
      end
    end
  end
end
