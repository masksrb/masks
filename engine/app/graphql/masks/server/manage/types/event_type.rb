module Masks
  module Server
    module Manage
      module Types
        class EventType < BaseObject
          field :id, ID, null: false
          field :action, String, null: false
          field :label, String, null: false
          field :created_at, GraphQL::Types::ISO8601DateTime, null: false
          field :ip_address, String
          field :location, String
          field :user_agent, String
          field :details, GraphQL::Types::JSON, null: false
          field :notes, [ String ], null: false, description: "The details in plain words, one per line. Times are in the zone the request's Time-Zone header names, such as America/New_York, then the manager's zoneinfo claim, then UTC."
          field :grave, Boolean, null: false, description: "Whether a manager should look at this event."

          field :actor, ActorType
          field :by, ActorType
          field :by_client, ClientType,
                description: "The client that did this through the manage API, signed in as itself. Null when a person did it."
          field :client, ClientType
          field :device, DeviceType
          field :organization, "Masks::Server::Manage::Types::OrganizationType"

          def location
            Locations.describe(object.ip_address)
          end

          def label
            I18n.t("events.actions.#{object.action}", default: object.action)
          end

          def notes
            EventNotes.new(object).to_a
          end

          def grave
            Event::GRAVE.include?(object.action)
          end
        end
      end
    end
  end
end
