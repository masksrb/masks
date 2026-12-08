module Masks
  module Server
    module Manage
      module Mutations
        class RotateSigningKey < BaseMutation
          requires :security

          argument :algorithm, String, required: false, description: "RS256, ES384, ES256, or ML-DSA-65. The tenant's signing algorithm when left out."

          field :signing_key, Types::SigningKeyType, null: false

          def resolve(algorithm: nil)
            key = Masks::Server::SigningKey.rotate!(tenant: Current.tenant, algorithm: algorithm!(algorithm || Current.tenant.signing_algorithm))

            audit!(Masks::Server::Event::SIGNING_KEY_ROTATED, kid: key.kid)

            { signing_key: key }
          end
        end
      end
    end
  end
end
