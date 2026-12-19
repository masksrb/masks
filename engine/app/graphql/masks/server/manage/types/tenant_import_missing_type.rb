module Masks
  module Server
    module Manage
      module Types
        class TenantImportMissingType < BaseObject
          description "A secret that has to be filled in."

          field :where, String, null: false, description: "What needs the secret, such as provider google.", resolver_method: :place
          field :name, String, null: false, description: "The setting that holds the secret, such as client_secret."

          def place
            object.where
          end
        end
      end
    end
  end
end
