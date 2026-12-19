module Masks
  module Server
    module Manage
      module Mutations
        class UpdateClient < BaseMutation
          requires :security

          argument :client_id, ID
          argument :name, String, required: false
          argument :grant_types, [ String ], required: false
          argument :redirect_uris, [ String ], required: false
          argument :post_logout_redirect_uris, [ String ], required: false
          argument :resources, [ String ], required: false
          argument :required_scopes, [ String ], required: false
          argument :allowed_scopes, [ String ], required: false
          argument :manage_roles, [ String ], required: false,
                   description: "The manage roles this client holds when it signs in as itself with client_credentials: masks:manage, masks:manage:security, masks:manage:support, or masks:manage:read. Only an owner can grant one, to an approved client that is not public and did not register itself."
          argument :subject_type, String, required: false
          argument :dpop_bound_access_tokens, Boolean, required: false
          argument :sector_identifier_uri, String, required: false
          argument :backchannel_logout_uri, String, required: false
          argument :backchannel_logout_session_required, Boolean, required: false
          argument :require_pushed_authorization_requests, Boolean, required: false
          argument :jwks, GraphQL::Types::JSON, required: false
          argument :jwks_uri, String, required: false
          argument :require_signed_request_object, Boolean, required: false
          argument :token_endpoint_auth_method, String, required: false
          argument :id_token_signed_response_alg, String, required: false,
                                                    description: "RS256, ES384, ES256, or ML-DSA-65 for this client's ID and logout tokens. Null follows the tenant. An ML-DSA-65 token is about 3.7 KB longer than an RS256 one."
          argument :access_token_signed_response_alg, String, required: false,
                                                        description: "RS256, ES384, ES256, or ML-DSA-65 for this client's access tokens. Null follows the tenant. Pick ML-DSA-65 only when every API these tokens go to checks ML-DSA-65. An ML-DSA-65 token is about 3.7 KB longer than an RS256 one."
          argument :saml_entity_id, String, required: false
          argument :saml_certificate, String, required: false
          argument :saml_name_id_format, String, required: false
          argument :saml_requests_signed, Boolean, required: false
          argument :saml_idp_initiated, Boolean, required: false
          argument :saml_attributes, GraphQL::Types::JSON, required: false
          argument :saml_slo_url, String, required: false,
                   description: "The application's single logout URL, which receives masks' logout messages over HTTP-POST. Empty stops single logout."
          argument :consent_required, Boolean, required: false
          argument :app_passwords, Boolean, required: false,
                   description: "Whether people may make an app password for this client. An app password signs in over LDAP and forward auth without a second factor, for this client alone."
          argument :access_token_lifetime, Integer, required: false,
                   description: "Seconds an access token lasts, from 60 to a day. Zero goes back to an hour."
          argument :refresh_token_lifetime, Integer, required: false,
                   description: "Seconds a refresh token lasts unused, from 300 to 400 days. Zero goes back to 30 days."
          argument :refresh_token_absolute_lifetime, Integer, required: false,
                   description: "Seconds from a sign-in until its refresh tokens stop, however often they are used, " \
                                "from 300 to 400 days. Zero goes back to 90 days."
          argument :allowed_groups, [ String ], required: false,
                   description: "Group keys, or organization roles as key:role, whose people may sign in to this client. Empty lets everyone in."
          argument :forward_auth_rules, GraphQL::Types::JSON, required: false,
                   description: "The ordered rules forward auth follows, for an app behind a proxy only. Each rule has `paths` " \
                                "(absolute, with * for one segment and ** for any depth), `methods`, `networks` (addresses or ranges), " \
                                "and `groups` it covers, and an `outcome` of open, one_factor, two_factor, token, or deny. Empty removes them all."
          argument :released_fields, GraphQL::Types::JSON, required: false,
                   description: "Names mapped to the profile field each one holds, or to `groups`. The name is a claim in the ID token and " \
                                "userinfo, a SAML attribute, or a header for an app behind a proxy. Replaces the whole map. Empty removes it."
          argument :sign_in_policy, ID, required: false
          argument :client_uri, String, required: false
          argument :logo_uri, String, required: false
          argument :tos_uri, String, required: false
          argument :policy_uri, String, required: false
          argument :consent_lifetime, Integer, required: false,
                   description: "Seconds a person's consent to this client lasts before they are asked again, from 300 to 400 days. Zero lets it last until revoked."
          argument :authorization_details_types, [ String ], required: false,
                   description: "The types of authorization detail this client may ask for."
          argument :authorization_details_schemas, GraphQL::Types::JSON, required: false,
                   description: "The types of authorization detail this client accepts as a resource, each mapped to a `label` shown at consent and a `schema` its entries are checked against. Only an approved client may declare types."

          field :client, Types::ClientType, null: false

          def resolve(client_id:, required_scopes: nil, allowed_scopes: nil, manage_roles: nil, sign_in_policy: nil,
                      token_endpoint_auth_method: nil, **attributes)
            client = client!(client_id)
            granting!(Scopes.union(required_scopes, allowed_scopes, manage_roles))

            authenticates!(client, token_endpoint_auth_method) if token_endpoint_auth_method

            unless sign_in_policy.nil?
              client.sign_in_policy = sign_in_policy.empty? ? nil : sign_in_policy!(sign_in_policy)

              refuse!("#{client.sign_in_policy.name} is archived") if client.sign_in_policy&.archived?
            end

            attributes[:consent_lifetime] = nil if attributes[:consent_lifetime]&.zero?
            attributes[:access_token_lifetime] = nil if attributes[:access_token_lifetime]&.zero?
            attributes[:refresh_token_lifetime] = nil if attributes[:refresh_token_lifetime]&.zero?
            attributes[:refresh_token_absolute_lifetime] = nil if attributes[:refresh_token_absolute_lifetime]&.zero?
            client.assign_attributes(attributes)
            client.response_types = client.default_response_types if attributes.key?(:grant_types)
            client.required_scopes = Scopes.join(required_scopes) unless required_scopes.nil?
            client.allowed_scopes = Scopes.join(allowed_scopes) unless allowed_scopes.nil?

            held = Scopes.list(client.manage_roles)
            client.manage_roles = Scopes.join(manage_roles).presence unless manage_roles.nil?
            keeps_itself!(client)

            reserved = Scopes.reserved(client.scope_list)

            if reserved.any? && !client.approved?
              refuse!("#{Scopes.join(reserved)} may only be granted to an approved client")
            end

            save!(client)

            client.refresh_logo! if attributes.key?(:logo_uri) && !client.saved_change_to_logo_uri?

            roles = Scopes.list(client.manage_roles)
            audit!(Masks::Server::Event::CLIENT_UPDATED, client: client, name: client.name,
                                                         **(roles == held ? {} : { was: held, now: roles }))

            { client: client }
          end

          private

            def keeps_itself!(client)
              return unless viewer.nil? && client.id == context[:client].id
              return if client.held_manage_roles.include?(Scopes::MANAGE)

              refuse!("a client cannot take #{Scopes::MANAGE} away from itself")
            end

            def authenticates!(client, method)
              if client.public? || method == "none"
                refuse!("a public client stays public, and a confidential one stays confidential")
              end

              client.token_endpoint_auth_method = method
              client.assign_attributes(secret_digest: nil, secret_check: nil) unless client.secret?
            end
        end
      end
    end
  end
end
