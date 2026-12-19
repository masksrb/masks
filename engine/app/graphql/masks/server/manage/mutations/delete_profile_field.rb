module Masks
  module Server
    module Manage
      module Mutations
        class DeleteProfileField < BaseMutation
          requires :security

          argument :key, String, description: "The field to delete, with every actor's value and every client's use of it."

          field :key, String, null: false

          def resolve(key:)
            field = profile_field!(key)
            field.destroy!
            audit!(Masks::Server::Event::PROFILE_FIELD_DELETED, key: field.key, name: field.name)

            { key: field.key }
          end
        end
      end
    end
  end
end
