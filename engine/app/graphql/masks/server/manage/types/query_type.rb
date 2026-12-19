module Masks
  module Server
    module Manage
      module Types
        class QueryType < BaseObject
          LIMIT = 50
          CEILING = 200

          field :viewer, ActorType, description: "The person whose token this is. Null when a client signed in as itself."
          field :viewer_client, ClientType, description: "The client that signed in as itself. Null when a person signed in."
          field :manage_levels, [ String ], null: false,
                                            description: "What the viewer's token may do here: read, support, security, and owner."
          field :tenant, TenantType, null: false

          include Actors
          include Clients
          include Providers
          include Organizations
          include Messaging
          include Activity
          include Status
          include Directory
          include Captchas
          include Passkeys

          def viewer
            context[:actor]
          end

          def viewer_client
            context[:client] if context[:actor].nil?
          end

          def manage_levels
            ManageRoles.levels(context[:roles]).map(&:to_s)
          end

          def tenant
            Current.tenant
          end

          private

            def bounded(limit)
              [ limit || LIMIT, CEILING ].min
            end
        end
      end
    end
  end
end
