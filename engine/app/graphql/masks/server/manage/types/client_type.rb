module Masks
  module Server
    module Manage
      module Types
        class ClientType < BaseObject
          field :client_id, ID, null: false
          field :name, String, null: false
          field :redirect_uris, [ String ], null: false
          field :post_logout_redirect_uris, [ String ], null: false
          field :grant_types, [ String ], null: false
          field :response_types, [ String ], null: false
          field :resources, [ String ], null: false
          field :required_scopes, [ String ], null: false
          field :allowed_scopes, [ String ], null: false
          field :manage_roles, [ String ], null: false,
                description: "The manage roles this client holds when it signs in as itself with client_credentials."
          field :access_token_lifetime, Integer,
                description: "Seconds an access token lasts. Null is an hour."
          field :refresh_token_lifetime, Integer,
                description: "Seconds a refresh token lasts unused. Each refresh starts it over. Null is 30 days."
          field :refresh_token_absolute_lifetime, Integer,
                description: "Seconds from a sign-in until its refresh tokens stop, however often they are used. Null is 90 days."
          field :allowed_groups, [ String ], null: false,
                description: "Group keys, or organization roles as key:role, whose people may sign in. Empty lets everyone in."
          field :forward_auth_rules, GraphQL::Types::JSON, null: false,
                description: "The ordered rules forward auth follows for an app behind a proxy. Each has `paths`, `methods`, " \
                             "`networks`, and `groups` it covers, and an `outcome` of open, one_factor, two_factor, token, or deny. " \
                             "The first rule that covers a request decides it. With no rule, a signed-in person who may sign in is let through."
          field :released_fields, GraphQL::Types::JSON, null: false,
                description: "What this client gets about a person beyond its scopes. Each name maps to a profile field, or to `groups`. " \
                             "The name is a claim in the ID token and userinfo, a SAML attribute, or a header for an app behind a proxy."
          field :namespaces, [ "Masks::Server::Manage::Types::NamespaceType" ], null: false
          field :token_endpoint_auth_method, String, null: false
          field :id_token_signed_response_alg, String, description: "The algorithm this client's ID and logout tokens are signed with, or null for the tenant's."
          field :access_token_signed_response_alg, String,
                description: "The algorithm this client's access tokens are signed with, or null for the tenant's. Access tokens for the manage API alone are signed with ML-DSA-65 unless this is set."
          field :subject_type, String, null: false
          field :dpop_bound_access_tokens, Boolean, null: false
          field :sector_identifier_uri, String
          field :application_type, String, null: false
          field :client_uri, String
          field :logo_uri, String
          field :tos_uri, String
          field :policy_uri, String
          field :logo_url, String do
            argument :size, Integer, required: false
          end
          field :backchannel_logout_uri, String
          field :backchannel_logout_session_required, Boolean, null: false
          field :require_pushed_authorization_requests, Boolean, null: false
          field :jwks, GraphQL::Types::JSON
          field :jwks_uri, String
          field :consent_lifetime, Integer,
                description: "Seconds a person's consent lasts before they are asked again. Null lasts until revoked."
          field :authorization_details_types, [ String ], null: false,
                description: "The types of authorization detail this client may ask for."
          field :authorization_details_schemas, GraphQL::Types::JSON, null: false,
                description: "The types of authorization detail this client accepts as a resource, with the label and schema of each."
          field :protocol, String, null: false
          field :saml_entity_id, String
          field :saml_certificate, String
          field :saml_name_id_format, String
          field :saml_requests_signed, Boolean, null: false
          field :saml_idp_initiated, Boolean, null: false
          field :saml_attributes, GraphQL::Types::JSON, null: false
          field :saml_slo_url, String,
                description: "Where masks posts a signed LogoutRequest when a person who signed in to this SAML application signs out, and its LogoutResponse when the application asks."
          field :require_signed_request_object, Boolean, null: false
          field :consent_required, Boolean, null: false
          field :app_passwords, Boolean, null: false,
                description: "Whether people may make an app password for this client, which LDAP and forward auth accept in place of their password and second factor."
          field :sign_in_policy, SignInPolicyType
          field :dynamic, Boolean, null: false
          field :approved_at, GraphQL::Types::ISO8601DateTime
          field :approved_by, ActorType
          field :enrolled_by, ClientType,
                description: "The app that enrolled this client as one of its machines. Archiving that app archives this client."
          field :enrolled, [ ClientType ], null: false,
                description: "The machines this app enrolled that are not archived."
          field :last_seen_at, GraphQL::Types::ISO8601DateTime,
                description: "When this client last got a token. Null if it never has."
          field :access_requests, [ "Masks::Server::Manage::Types::AccessRequestType" ], null: false,
                description: "Actors turned away from this client who asked for access and are waiting."
          field :archived_at, GraphQL::Types::ISO8601DateTime
          field :secret_expires_at, GraphQL::Types::ISO8601DateTime
          field :created_at, GraphQL::Types::ISO8601DateTime, null: false

          field :delegations, [ "Masks::Server::Manage::Types::DelegationType" ], null: false

          field :consents, [ "Masks::Server::Manage::Types::ConsentType" ], null: false do
            argument :limit, Integer, required: false
          end

          field :tokens, [ "Masks::Server::Manage::Types::TokenType" ], null: false do
            argument :limit, Integer, required: false
          end

          field :events, [ "Masks::Server::Manage::Types::EventType" ], null: false do
            argument :limit, Integer, required: false
          end

          def enrolled
            object.enrolled.active.order(:name)
          end

          def access_requests
            object.access_requests.open.includes(:actor).order(:created_at)
          end

          def last_seen_at
            Masks::Server::Token.where(kind: TokenType::GRANTS, client_id: object.id).maximum(:created_at)
          end

          def tokens(limit: nil)
            Masks::Server::Token.where(kind: TokenType::GRANTS, client_id: object.id)
                   .live
                   .includes(:actor, :device)
                   .order(created_at: :desc)
                   .limit([ limit || QueryType::LIMIT, QueryType::CEILING ].min)
          end

          def delegations
            Masks::Server::Delegation.live.where(client_id: object.id).includes(:actor, connection: :provider).order(created_at: :desc)
          end

          def consents(limit: nil)
            Masks::Server::Consent.live
                     .where(client_id: object.id)
                     .includes(:actor)
                     .order(updated_at: :desc)
                     .limit([ limit || QueryType::LIMIT, QueryType::CEILING ].min)
          end

          def events(limit: nil)
            Masks::Server::Event
              .where(client_id: object.id)
              .newest_first
              .includes(:actor, :by, :by_client, :device)
              .limit(Masks::Server::Event.bounded(limit))
          end

          def logo_url(size: nil)
            object.logo_url(context[:actor], size: size)
          end

          def required_scopes
            Scopes.list(object.required_scopes)
          end

          def manage_roles
            Scopes.list(object.manage_roles)
          end

          def allowed_scopes
            Scopes.list(object.allowed_scopes)
          end
        end
      end
    end
  end
end
