module Masks
  module Server
    module Manage
      module Types
        class PasskeyModelType < BaseObject
          field :aaguid, ID, null: false
          field :name, String, null: false
          field :certification, String
          field :compromise, String, description: "The FIDO status that reports this model as compromised, or null."
        end
      end
    end
  end
end
