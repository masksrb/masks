module Masks
  module Server
    module Manage
      module Mutations
        class UpdateGroup < BaseMutation
          include GroupSource

          requires :security

          argument :key, String
          argument :name, String, required: false
          argument :gid_number, Integer, required: false,
                   description: "The group's numeric id on Linux, from 1000 to 2147483646 outside 60001 to 65535. An id another account or group held is refused."

          field :group, Types::GroupType, null: false

          def resolve(key:, name: nil, gid_number: nil, **source)
            group = group!(key)
            group.name = name unless name.nil?
            group.gid_number = gid_number unless gid_number.nil?
            fill_source(group, **source)
            save!(group)

            { group: group.reload }
          end
        end
      end
    end
  end
end
