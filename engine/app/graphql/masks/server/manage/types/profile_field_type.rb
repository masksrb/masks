module Masks
  module Server
    module Manage
      module Types
        class ProfileFieldType < BaseObject
          description "A field this tenant keeps about each actor, beyond the standard profile."

          field :key, String, null: false, description: "The name the API, SCIM, and MASKS_CONFIG know the field by. It never changes."
          field :name, String, null: false
          field :description, String
          field :multiple, Boolean, null: false, description: "Whether the field holds a list of values."
          field :self_service, Boolean, null: false, description: "Whether people fill in the field on their own account page."
          field :created_at, GraphQL::Types::ISO8601DateTime, null: false
        end
      end
    end
  end
end
