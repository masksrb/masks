module Masks
  module Server
    require "test_helper"

    class ProfileFieldsScimTest < ActionDispatch::IntegrationTest
      setup do
        host! host_for(@tenant)
        @manager = create_actor(nickname: "manager", scopes: "openid masks:manage")
        @secret = within { ProvisioningToken.issue!(label: "Entra", by: @manager).secret }
        within do
          ProfileField.create!(key: "department", name: "Department")
          ProfileField.create!(key: "badges", name: "Badges", multiple: true)
        end
      end

      def scim(method, path, body: nil)
        send(method, "/scim/v2#{path}", params: body&.to_json,
                                        headers: { "CONTENT_TYPE" => Scim::MEDIA_TYPE, "HTTP_AUTHORIZATION" => "Bearer #{@secret}" })

        response.body.present? ? JSON.parse(response.body) : nil
      end

      def document(**fields)
        { "schemas" => [ Scim::USER, Scim::FIELDS ], "userName" => "ada@example.com", "active" => true,
          "emails" => [ { "value" => "ada@example.com", "primary" => true } ], Scim::FIELDS => fields.stringify_keys }
      end

      def amend(id, *operations)
        scim(:patch, "/Users/#{id}", body: { "schemas" => [ Scim::PATCH ], "Operations" => operations })
      end

      test "a provisioning system writes the fields and reads them back" do
        body = scim(:post, "/Users", body: document(department: "Research", badges: %w[north south]))

        assert_response :created
        assert_includes body["schemas"], Scim::FIELDS
        assert_equal({ "department" => "Research", "badges" => %w[north south] }, body[Scim::FIELDS])

        amend(body["id"], { "op" => "replace", "path" => "#{Scim::FIELDS}:department", "value" => "Sales" })
        assert_response :success
        amend(body["id"], { "op" => "replace", "value" => { Scim::FIELDS => { "badges" => [ "west" ] } } })
        assert_response :success
        assert_equal({ "department" => "Sales", "badges" => [ "west" ] }, scim(:get, "/Users/#{body['id']}")[Scim::FIELDS])

        amend(body["id"], { "op" => "remove", "path" => "#{Scim::FIELDS}:badges" })
        assert_equal({ "department" => "Sales" }, scim(:get, "/Users/#{body['id']}")[Scim::FIELDS])

        scim(:put, "/Users/#{body['id']}", body: document(badges: [ "east" ]))
        assert_equal({ "badges" => [ "east" ] }, scim(:get, "/Users/#{body['id']}")[Scim::FIELDS])
      end

      test "a list for a field that holds one value is refused" do
        scim(:post, "/Users", body: document(department: %w[a b]))

        assert_response :bad_request
      end

      test "the schema names each field" do
        schema = scim(:get, "/Schemas/#{Scim::FIELDS}")

        assert_equal %w[badges department], schema["attributes"].map { |held| held["name"] }.sort
        assert_equal [ { "schema" => Scim::FIELDS, "required" => false } ], scim(:get, "/ResourceTypes/User")["schemaExtensions"]
      end

      test "an organization's token neither reads nor writes the fields" do
        organization = within { Organization.create!(key: "acme", name: "Acme") }
        @secret = within { ProvisioningToken.issue!(label: "Acme", by: @manager, organization: organization).secret }
        within do
          provider = Provider.create!(key: "acme-idp", name: "Acme IdP", organization: organization, issuer: "https://idp.example.com",
                                      authorization_url: "https://idp.example.com/authorize", token_url: "https://idp.example.com/token",
                                      jwks_uri: "https://idp.example.com/jwks", client_id: "c", client_secret: "s")
          DomainClaim.create!(domain: "example.com", provider: provider).update_columns(verified_at: Time.current)
        end
        body = scim(:post, "/Users", body: document(department: "Research"))

        assert_response :created
        assert_nil body[Scim::FIELDS]
        assert_equal({}, within { Actor.find_by!(uuid: body["id"]).profile_values })
      end
    end
  end
end
