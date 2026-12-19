module Masks
  module Server
    module Manage
      module Mutations
        class CreateClient < BaseMutation
          requires :security

          argument :name, String
          argument :grant_types, [ String ], required: false
          argument :redirect_uris, [ String ], required: false
          argument :post_logout_redirect_uris, [ String ], required: false
          argument :resources, [ String ], required: false
          argument :required_scopes, [ String ], required: false
          argument :allowed_scopes, [ String ], required: false
          argument :manage_roles, [ String ], required: false,
                   description: "The manage roles this client holds when it signs in as itself with client_credentials: masks:manage, masks:manage:security, masks:manage:support, or masks:manage:read. Only an owner can grant one, to an approved client that is not public and did not register itself."
          argument :token_endpoint_auth_method, String, required: false
          argument :dpop_bound_access_tokens, Boolean, required: false
          argument :jwks, GraphQL::Types::JSON, required: false
          argument :jwks_uri, String, required: false
          argument :require_signed_request_object, Boolean, required: false

          field :client, Types::ClientType, null: false
          field :secret, String

          def resolve(name:, grant_types: [ Masks::Server::Client::CLIENT_CREDENTIALS ], required_scopes: [], allowed_scopes: [], manage_roles: [],
                      token_endpoint_auth_method: Masks::Server::Client::DEFAULT_AUTH_METHOD, **attributes)
            granting!(Scopes.union(required_scopes, allowed_scopes, manage_roles))

            client = Masks::Server::Client.new(
              client_id: SecureRandom.uuid,
              name: name,
              grant_types: grant_types,
              response_types: Masks::Server::Client.response_types_for(grant_types),
              required_scopes: Scopes.join(required_scopes),
              allowed_scopes: Scopes.join(allowed_scopes),
              manage_roles: Scopes.join(manage_roles).presence,
              token_endpoint_auth_method: token_endpoint_auth_method,
              dynamic: false,
              approved_at: Time.current,
              approved_by: viewer,
              **attributes.compact
            )

            client.issue_secret! if client.secret?
            save!(client)

            audit!(Masks::Server::Event::CLIENT_CREATED, client: client, name: client.name, grant_types: client.grant_types,
                                                                manage_roles: client.held_manage_roles.presence)

            { client: client, secret: client.secret }
          end
        end
      end
    end
  end
end
