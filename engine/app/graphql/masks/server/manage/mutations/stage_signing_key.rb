module Masks
  module Server
    module Manage
      module Mutations
        class StageSigningKey < BaseMutation
          requires :security

          argument :algorithm, String, required: false, description: "RS256, ES384, ES256, or ML-DSA-65. The tenant's signing algorithm when left out."

          field :signing_key, Types::SigningKeyType, null: false

          def resolve(algorithm: nil)
            tenant = Current.tenant
            algorithm = algorithm!(algorithm || tenant.signing_algorithm)

            if Masks::Server::SigningKey.staged.signing(algorithm).exists?
              refuse!("a #{algorithm} key is already staged — activate or discard it before staging another")
            end

            key = Masks::Server::SigningKey.stage!(tenant: tenant, algorithm: algorithm)

            audit!(Masks::Server::Event::SIGNING_KEY_STAGED, kid: key.kid)

            { signing_key: key }
          end
        end
      end
    end
  end
end
