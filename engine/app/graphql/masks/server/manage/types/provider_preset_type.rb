module Masks
  module Server
    module Manage
      module Types
        class ProviderPresetType < BaseObject
          field :key, ID, null: false
          field :name, String, null: false
          field :protocol, String, null: false
          field :protocol_family, String,
                description: "The built-in protocol this one works as: oidc, oauth2, saml, or mcp."
          field :protocol_name, String,
                description: "The name a registered protocol was given. null for a built-in protocol."
          field :asks, [ String ], null: false
          field :needs, [ String ], null: false
          field :defaults, GraphQL::Types::JSON, null: false
          field :guide, String
          field :trusts_email, Boolean, null: false
          field :custom, Boolean, null: false, method: :custom?
          field :delegated_scopes, [ String ], null: false
          field :delegates, Boolean, null: false, method: :delegates?
        end
      end
    end
  end
end
