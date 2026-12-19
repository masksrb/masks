module Masks
  module Server
    module Manage
      module Mutations
        class PreviewTenantImport < TenantFileMutation
          requires :owner, person: true

          description "Reads a tenant file and answers what importing it would change. Nothing is changed."

          argument :file, Types::UploadType, description: "The YAML file an export wrote."

          field :result, Types::TenantImportType, null: false

          def resolve(file:)
            reading(file) { |import| { result: import.preview } }
          end
        end
      end
    end
  end
end
