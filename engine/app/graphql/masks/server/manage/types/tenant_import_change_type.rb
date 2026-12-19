module Masks
  module Server
    module Manage
      module Types
        class TenantImportChangeType < BaseObject
          description "One thing an import adds or changes."

          field :section, String, null: false, description: "The part of the file, such as apps. tenant for the tenant's own settings."
          field :key, String, description: "The key of the app, provider, or other item. Null for the tenant's own settings."
          field :added, Boolean, null: false, description: "Whether the item is new here."
          field :settings, [ String ], null: false, description: "The names of the settings that change. Empty for a new item."
        end
      end
    end
  end
end
