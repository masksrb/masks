module Masks
  module Server
    module Manage
      module Mutations
        class CreateProfileField < BaseMutation
          requires :security

          argument :key, String, description: "Lowercase letters, digits, and underscores, starting with a letter."
          argument :name, String
          argument :description, String, required: false
          argument :multiple, Boolean, required: false
          argument :self_service, Boolean, required: false, description: "Lets people fill in the field on their own account page. Off leaves it to managers."

          field :profile_field, Types::ProfileFieldType, null: false

          def resolve(**attributes)
            field = save!(Masks::Server::ProfileField.new(attributes.compact))
            audit!(Masks::Server::Event::PROFILE_FIELD_CREATED, key: field.key, name: field.name)

            { profile_field: field }
          end
        end
      end
    end
  end
end
