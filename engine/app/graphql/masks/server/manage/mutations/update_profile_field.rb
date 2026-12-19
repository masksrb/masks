module Masks
  module Server
    module Manage
      module Mutations
        class UpdateProfileField < BaseMutation
          requires :security

          argument :key, String
          argument :name, String, required: false
          argument :description, String, required: false
          argument :multiple, Boolean, required: false
          argument :self_service, Boolean, required: false

          field :profile_field, Types::ProfileFieldType, null: false

          def resolve(key:, **attributes)
            field = profile_field!(key)
            field.assign_attributes(attributes)
            changed = field.changed
            save!(field)
            audit!(Masks::Server::Event::PROFILE_FIELD_UPDATED, key: field.key, name: field.name, changed: changed)

            { profile_field: field }
          end
        end
      end
    end
  end
end
