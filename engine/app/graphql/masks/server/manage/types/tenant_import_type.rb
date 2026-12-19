module Masks
  module Server
    module Manage
      module Types
        class TenantImportType < BaseObject
          description "What importing a tenant file changes."

          field :changes, [ TenantImportChangeType ], null: false
          field :missing, [ TenantImportMissingType ], null: false,
                description: "The secrets the file names and does not hold. Fill them in after the import."
          field :messages, [ String ], null: false,
                description: "What the import has to say, such as a new client secret. Secrets and links are shown here once, and never in a preview."
        end
      end
    end
  end
end
