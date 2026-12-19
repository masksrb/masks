module Masks
  module Server
    module Manage
      module Mutations
        class ExportTenant < BaseMutation
          requires :owner, person: true

          description "Prepares a download of the tenant's settings as one YAML file, in the format MASKS_CONFIG reads. " \
                      "The link works for ten minutes, in a browser signed in as the manager who asked for it. " \
                      "The file itself is never part of this answer."

          argument :secrets, Boolean, required: false, default_value: false,
                   description: "Puts the secrets the tenant holds in the file. The browser then needs a sign-in from the last 15 minutes."

          field :url, String, null: false
          field :expires_at, GraphQL::Types::ISO8601DateTime, null: false

          def resolve(secrets:)
            if Masks::Server::Throttle.crowded?(:export, [ Current.tenant.id, viewer.id ].join(":"), named: "tenant")
              refuse!("too many exports were asked for this hour, try again later")
            end

            token = Masks::Server::Declared::Download.new(by: viewer.uuid, secrets: secrets).token(Current.tenant)

            {
              url: "#{Current.origin}/manage/tenant-exports/#{ERB::Util.url_encode(token)}",
              expires_at: Masks::Server::Declared::Download::LIFETIME.from_now
            }
          end
        end
      end
    end
  end
end
