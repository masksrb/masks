module Masks
  module Server
    module Manage
      module Types
        class QueryType
          module Passkeys
            extend ActiveSupport::Concern
            include GraphQL::Schema::Member::GraphQLTypeNames

            included do
              field :passkey_models, [ PasskeyModelType ], null: false,
                    description: "The authenticator models whose attestation this server can verify, from the stored FIDO metadata."

              field :passkey_lockout, PasskeyLockoutType, null: false,
                    description: "Who a policy's passkey rules would refuse. Arguments left out keep the policy's saved settings." do
                argument :policy, ID, required: false, description: "The policy's key. Left out, the rules are counted against every actor."
                argument :organization, ID, required: false, description: "Counts only the members of this organization."
                argument :first_factors, [ String ], required: false
                argument :passkey_attestation, Boolean, required: false
                argument :passkey_models, [ String ], required: false
                argument :refuse_compromised_passkeys, Boolean, required: false
                argument :everyone, Boolean, required: false, description: "Counts every actor, wherever the policy applies now."
              end
            end

            def passkey_models
              Masks::Server::Authenticator.attestable.select(:id, :aaguid, :name, :certification, :statuses).order(:name)
            end

            def passkey_lockout(policy: nil, organization: nil, everyone: false, **rules)
              held = policy.present? ? Masks::Server::SignInPolicy.find_by(key: policy) : nil
              held ||= Masks::Server::SignInPolicy.default
              held.assign_attributes(rules.compact)

              named = organization.present? ? Masks::Server::Organization.find_by(key: organization) : nil

              raise GraphQL::ExecutionError, "no organization keyed #{organization}" if organization.present? && named.nil?

              Masks::Server::PasskeyLockout.new(held, organization: named, everyone: everyone)
            end
          end
        end
      end
    end
  end
end
