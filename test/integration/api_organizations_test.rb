module Masks
  module Server
    require "test_helper"

    class ApiOrganizationsTest < ActionDispatch::IntegrationTest
      setup do
        host! host_for(@tenant)

        @ada = create_actor(@tenant, nickname: "ada", email: "ada@example.com")
        @client = founding_client
      end

      def founding_client(scopes: "openid profile email masks:organizations")
        client = create_client(token_endpoint_auth_method: "client_secret_basic", allowed_scopes: scopes, approved_at: Time.current,
                               consent_required: false)

        within(@tenant) do
          secrets[client.client_id] = client.issue_secret!
          client.save!
        end

        client
      end

      def secrets
        @secrets ||= {}
      end

      def found(client: @client, secret: secrets[client.client_id], **fields)
        post "/organizations", params: { client_id: client.client_id, client_secret: secret, **fields }.compact

        JSON.parse(response.body)
      end

      def refusals(body)
        body.fetch("refusals") { flunk body.inspect }.map { |held| [ held["field"], held["reason"] ] }
      end

      test "a client holding masks:organizations creates an organization owned by the person it names" do
        body = found(key: "acme", name: "Acme", owner: @ada.uuid)

        assert_response :created
        assert_equal "no-store", response.headers["Cache-Control"]
        assert_equal({ "key" => "acme", "name" => "Acme" }, body["organization"].slice("key", "name"))
        assert_equal @ada.uuid, body["owner"]

        within(@tenant) do
          organization = Organization.find_by!(key: "acme")

          assert_equal Organization::OWNER, organization.membership_for(@ada).role
          assert Event.exists?(action: Event::ORGANIZATION_CREATED, actor: @ada, client: @client)
        end
      end

      test "the key names the organization when no name is sent" do
        body = found(key: "acme", owner: @ada.uuid)

        assert_response :created
        assert_equal "acme", body.dig("organization", "name")
      end

      test "a client without the scope is refused" do
        plain = founding_client(scopes: "openid profile email")

        body = found(client: plain, key: "acme", owner: @ada.uuid)

        assert_response :forbidden
        assert_equal "unauthorized_client", body["error"]
        within(@tenant) { assert_not Organization.exists?(key: "acme") }
      end

      test "a wrong secret is refused" do
        found(secret: "wrong", key: "acme", owner: @ada.uuid)

        assert_response :unauthorized
        within(@tenant) { assert_not Organization.exists?(key: "acme") }
      end

      test "a taken key is refused and the first owner keeps the organization" do
        found(key: "acme", owner: @ada.uuid)
        grace = create_actor(@tenant, nickname: "grace", email: "grace@example.com")

        body = found(key: "acme", owner: grace.uuid)

        assert_response :bad_request
        assert_equal [ [ "key", "taken-key" ] ], refusals(body)
        within(@tenant) { assert_nil Organization.find_by!(key: "acme").membership_for(grace) }
      end

      test "a key that is not lower case letters, digits, and hyphens is refused" do
        body = found(key: "Acme Inc", owner: @ada.uuid)

        assert_response :bad_request
        assert_equal [ [ "key", "invalid-key" ] ], refusals(body)
      end

      test "an owner masks does not hold is refused" do
        body = found(key: "acme", owner: SecureRandom.uuid)

        assert_response :bad_request
        assert_equal [ [ "owner", "unknown-owner" ] ], refusals(body)
        within(@tenant) { assert_not Organization.exists?(key: "acme") }
      end

      test "a suspended owner is refused" do
        within(@tenant) { @ada.suspend!(reason: Actor::MANAGER) }

        body = found(key: "acme", owner: @ada.uuid)

        assert_response :bad_request
        assert_equal [ [ "owner", "unknown-owner" ] ], refusals(body)
      end

      test "an owner in another tenant is refused" do
        stranger = create_actor(other_tenant, nickname: "eve", email: "eve@example.com")

        body = found(key: "acme", owner: stranger.uuid)

        assert_response :bad_request
        assert_equal [ [ "owner", "unknown-owner" ] ], refusals(body)
      end

      test "discovery names the organization endpoint" do
        get "/.well-known/openid-configuration"

        assert_equal "#{issuer_for(@tenant).url}/organizations", JSON.parse(response.body)["organization_endpoint"]
      end
    end
  end
end
