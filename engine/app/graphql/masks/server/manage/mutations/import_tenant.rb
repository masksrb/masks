module Masks
  module Server
    module Manage
      module Mutations
        class ImportTenant < TenantFileMutation
          requires :owner, person: true

          description "Applies a tenant file to this tenant, all of it or none of it. What the file leaves out stays as it is."

          argument :file, Types::UploadType, description: "The YAML file an export wrote."

          field :result, Types::TenantImportType, null: false

          def resolve(file:)
            reading(file) { |import| { result: import.apply! } }
          end
        end
      end
    end
  end
end
