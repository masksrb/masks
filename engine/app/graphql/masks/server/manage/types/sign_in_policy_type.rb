module Masks
  module Server
    module Manage
      module Types
        class SignInPolicyType < BaseObject
          field :key, ID, null: false
          field :name, String, null: false
          field :signup, Boolean, null: false
          field :nickname, String, null: false
          field :email, String, null: false
          field :email_verified, Boolean, null: false
          field :phone, String, null: false
          field :phone_verified, Boolean, null: false
          field :password_minimum, Integer, null: false
          field :refuse_common_passwords, Boolean, null: false
          field :password_required, Boolean, null: false,
                                             description: "Every account made at signup sets a password, and a passkey alone is not offered."
          field :first_factors, [ String ], null: false
          field :second_factors, [ String ], null: false
          field :second_factor_required, Boolean, null: false
          field :apps_require_second_factor, Boolean, null: false
          field :refuse_breached_passwords, Boolean, null: false
          field :proof_of_work, Integer, null: false,
                                         description: "Leading zero bits a browser finds by hashing before it signs up. 0 turns the check off."
          field :captcha, String, null: false,
                                  description: "When the tenant's captcha is asked for: off, signup, or always."
          field :risk_step_up_at, Integer
          field :risk_refuse_at, Integer
          field :session_lifetime, Integer, description: "Seconds a session lasts after signing in, or null for 14 days."
          field :session_idle_timeout, Integer, description: "Seconds of inactivity that end a session, or null."
          field :email_domains, [ String ], null: false
          field :providers, [ String ]
          field :confirmation, String, null: false
          field :hidden, Boolean, null: false
          field :signup_scopes, [ String ], null: false
          field :accepts, [ String ], null: false,
                                      description: "What a path under a mask that names this policy takes: session, token, or both."
          field :passkey_attestation, Boolean, null: false,
                                               description: "A passkey must prove its model with attestation that the stored FIDO metadata verifies."
          field :passkey_models, [ String ], null: false,
                                             description: "The AAGUIDs of the models accepted, or empty for every model. A list also needs attestation."
          field :refuse_compromised_passkeys, Boolean, null: false,
                                                       description: "Refuses a passkey whose model the FIDO metadata reports as compromised."
          field :clients, [ "Masks::Server::Manage::Types::ClientType" ], null: false
          field :default, Boolean, null: false
          field :archived_at, GraphQL::Types::ISO8601DateTime
          field :created_at, GraphQL::Types::ISO8601DateTime

          def signup_scopes
            object.signup_scope_list
          end

          def clients
            object.clients.reject(&:archived?).sort_by(&:name)
          end

          def default
            Current.tenant.sign_in_policy_id == object.id
          end
        end
      end
    end
  end
end
