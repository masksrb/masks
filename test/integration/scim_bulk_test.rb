module Masks
  module Server
    require "test_helper"

    class ScimBulkTest < ActionDispatch::IntegrationTest
      BASE = "/scim/v2".freeze

      setup do
        ::Rails.cache.clear
        host! host_for(@tenant)
        @manager = create_actor(nickname: "manager", scopes: "openid masks:manage")
        @acme = within { Organization.create!(key: "acme", name: "Acme", roles: [ "billing" ]) }
        within do
          provider = Provider.create!(key: "acme-idp", name: "Acme IdP", organization: @acme, issuer: "https://idp.acme.example",
                                      authorization_url: "https://idp.acme.example/authorize", token_url: "https://idp.acme.example/token",
                                      jwks_uri: "https://idp.acme.example/jwks", client_id: "c", client_secret: "s")
          DomainClaim.create!(domain: "acme.example", provider: provider).update_columns(verified_at: Time.current)
        end
        @secret = within { ProvisioningToken.issue!(label: "Entra", by: @manager).secret }
        @acme_secret = within { ProvisioningToken.issue!(label: "Acme Entra", by: @manager, organization: @acme).secret }
      end

      def send_raw(raw, secret: @secret)
        post "#{BASE}/Bulk", params: raw, headers: { "CONTENT_TYPE" => Scim::MEDIA_TYPE, "HTTP_AUTHORIZATION" => "Bearer #{secret}" }

        JSON.parse(response.body)
      end

      def bulk(*operations, secret: @secret, **options)
        send_raw({ schemas: [ Scim::Bulk::REQUEST ], Operations: operations, **options }.to_json, secret: secret)
      end

      def add(bulk_id, name, **data)
        { method: "POST", path: "/Users", bulkId: bulk_id, data: { schemas: [ Scim::USER ], userName: name, **data } }
      end

      def statuses(body)
        body["Operations"].map { |held| held["status"] }
      end

      def billing
        "#{@acme.uuid}.billing"
      end

      def role_of(nickname_or_email)
        within { @acme.memberships.joins(:actor).find_by!(actors: { email: nickname_or_email }).role }
      end

      test "operations create, change, and remove people, and each answers as it would alone" do
        ada = create_actor(nickname: "ada")
        bob = create_actor(nickname: "bob")

        body = bulk(
          add("new", "grace@example.com"),
          { method: "PATCH", path: "/Users/#{ada.uuid}", data: { schemas: [ Scim::PATCH ], Operations: [ { op: "replace", path: "displayName", value: "Ada L" } ] } },
          { method: "patch", path: "/Users/#{ada.uuid}", data: [ { op: "replace", path: "locale", value: "fr" } ] },
          { method: "DELETE", path: "/Users/#{bob.uuid}" },
          { method: "DELETE", path: "/Users/#{SecureRandom.uuid}" }
        )

        assert_response :ok
        assert_equal Scim::MEDIA_TYPE, response.media_type
        assert_equal [ Scim::Bulk::RESPONSE ], body["schemas"]
        assert_equal %w[201 200 200 204 404], statuses(body)

        grace = within { Actor.find_by!(email: "grace@example.com") }
        made = body["Operations"].first
        assert_equal "new", made["bulkId"]
        assert_equal "#{origin_for(@tenant)}#{BASE}/Users/#{grace.uuid}", made["location"]
        assert made["version"].present?
        assert_nil made["response"]
        assert_equal "#{origin_for(@tenant)}#{BASE}/Users/#{bob.uuid}", body["Operations"][3]["location"]
        assert_equal "no user has that id", body["Operations"].last.dig("response", "detail")

        within do
          assert_equal [ "Ada L", "fr" ], ada.reload.then { |held| [ held.name, held.locale ] }
          assert_not Actor.exists?(bob.id)
        end
      end

      test "a reference is resolved whichever order the operations come in" do
        body = bulk(
          { method: "PATCH", path: "/Groups/#{billing}",
            data: { schemas: [ Scim::PATCH ], Operations: [ { op: "add", path: "members", value: [ { value: "bulkId:ada" }, { value: "bulkId:bob" } ] } ] } },
          add("ada", "ada@acme.example"),
          add("bob", "bob@acme.example"),
          { method: "PATCH", path: "/Users/bulkId:ada", data: [ { op: "replace", path: "displayName", value: "Ada" } ] },
          secret: @acme_secret
        )

        assert_equal %w[200 201 201 200], statuses(body)
        assert_equal %w[billing billing], [ role_of("ada@acme.example"), role_of("bob@acme.example") ]
        assert_equal "Ada", within { Actor.find_by!(email: "ada@acme.example").name }
      end

      test "a reference to nothing, to a failure, or to itself is a conflict" do
        taken = create_actor(nickname: "taken", email: "taken@example.com")

        body = bulk(
          { method: "DELETE", path: "/Users/bulkId:nobody" },
          add("failed", taken.email),
          { method: "DELETE", path: "/Users/bulkId:failed" },
          add("self", "self@example.com", title: "bulkId:self")
        )

        assert_equal %w[409 409 409 409], statuses(body)
        assert_match "no POST in this request", body["Operations"].first.dig("response", "detail")
        assert_match "created nothing", body["Operations"][2].dig("response", "detail")
        assert_match "refers back", body["Operations"].last.dig("response", "detail")
      end

      test "failOnErrors stops after that many errors" do
        missing = -> { { method: "DELETE", path: "/Users/#{SecureRandom.uuid}" } }

        body = bulk(add("one", "one@example.com"), missing.call, missing.call, add("two", "two@example.com"), failOnErrors: 2)

        assert_equal %w[201 404 404], statuses(body)
        within { assert_not Actor.exists?(email: "two@example.com") }

        body = bulk(missing.call, add("two", "two@example.com"))

        assert_equal %w[404 201], statuses(body)
      end

      test "an operation is held to the rules it is held to alone" do
        boss = create_actor(nickname: "boss", email: "boss@example.com", scopes: "openid masks:manage")

        password = { method: "PATCH", path: "/Users/#{boss.uuid}", data: [ { op: "replace", path: "password", value: "taken-over-1" } ] }
        stale = { method: "PATCH", path: "/Users/#{boss.uuid}", version: 'W/"1"', data: [ { op: "replace", path: "displayName", value: "B" } ] }

        assert_equal %w[403 412], statuses(bulk(password, stale))
        assert_equal %w[404], statuses(bulk(password, secret: @acme_secret))
        assert_equal %w[400], statuses(bulk(add("x", "eve@elsewhere.example"), secret: @acme_secret))
        assert_not within { boss.reload.authenticate("taken-over-1") }
      end

      test "a token that does not provision is refused before anything runs" do
        bulk(add("x", "eve@example.com"), secret: "wrong")

        assert_response :unauthorized
        within { assert_not Actor.exists?(email: "eve@example.com") }
      end

      test "a malformed operation is refused on its own" do
        body = bulk(
          { method: "GET", path: "/Users" },
          { method: "POST", path: "/Bulk", bulkId: "b", data: {} },
          { method: "POST", path: "/Users", data: { userName: "x@example.com" } },
          { method: "DELETE", path: "/Users" },
          { method: "DELETE", path: "/Users/../../manage" },
          add("ok", "ok@example.com")
        )

        assert_equal %w[400 400 400 400 400 201], statuses(body)
      end

      test "a malformed request is refused whole" do
        send_raw({ Operations: [] }.to_json)
        assert_response :bad_request

        bulk(add("same", "a@example.com"), add("same", "b@example.com"))
        assert_response :bad_request

        bulk(add("a", "a@example.com"), failOnErrors: 0)
        assert_response :bad_request

        within { assert_not Actor.exists?(email: "a@example.com") }
      end

      test "a request over either limit is refused" do
        bulk(*Array.new(101) { |index| add(index.to_s, "p#{index}@example.com") })
        assert_response :content_too_large

        send_raw("{\"schemas\":[\"#{Scim::Bulk::REQUEST}\"],\"Operations\":[],\"pad\":\"#{'x' * 1.megabyte}\"}")
        assert_response :content_too_large
        within { assert_not Actor.exists?(email: "p0@example.com") }
      end
    end
  end
end
