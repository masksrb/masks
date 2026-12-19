module Masks
  module Server
    module Manage
      module Types
        class PasskeyType < BaseObject
          field :id, ID, null: false
          field :label, String, null: false
          field :aaguid, String
          field :certification, String
          field :compromise, String
          field :attested, Boolean, null: false,
                                    description: "Whether the passkey proved its model with attestation when it was added."
          field :refusal, String,
                description: "Why the tenant's policy refuses this passkey: passkey-compromised, passkey-unattested, or passkey-model-refused. Null when it accepts it."
          field :user_verified, Boolean, null: false
          field :last_used_at, GraphQL::Types::ISO8601DateTime
          field :created_at, GraphQL::Types::ISO8601DateTime, null: false

          def refusal
            Masks::Server::SignInPolicy.for(tenant: Current.tenant).passkey_refusal(object)
          end

          def certification
            object.authenticator&.certification
          end
        end
      end
    end
  end
end
