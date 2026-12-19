module Masks
  module Server
    module Manage
      module Mutations
        class UpdateActor < BaseMutation
          requires :support

          argument :uuid, ID
          argument :nickname, String, required: false
          argument :email, String, required: false
          argument :phone, String, required: false
          argument :name, String, required: false
          argument :given_name, String, required: false
          argument :family_name, String, required: false
          argument :middle_name, String, required: false
          argument :profile_url, String, required: false
          argument :picture_url, String, required: false
          argument :website_url, String, required: false
          argument :gender, String, required: false
          argument :birthdate, String, required: false
          argument :zoneinfo, String, required: false
          argument :locale, String, required: false
          argument :profile_values, GraphQL::Types::JSON, required: false,
                   description: "The tenant's own profile fields to change, each key mapped to a value, or to a list for a field that holds several. " \
                                "Null clears a field, and a field left out stays as it is. Needs masks:manage or masks:manage:security."
          argument :uid_number, Integer, required: false,
                   description: "The actor's numeric user id on Linux, from 1000 to 2147483646 outside 60001 to 65535. masks allocates one when none is set. " \
                                "An id another account or group held is refused. Needs masks:manage or masks:manage:security."
          argument :gid_number, Integer, required: false,
                   description: "The numeric id of the actor's primary group on Linux. It follows uidNumber unless it is set."
          argument :home_directory, String, required: false, description: "The actor's home directory on Linux. Null goes back to /home and their nickname."
          argument :login_shell, String, required: false, description: "The actor's shell on Linux. Null goes back to /bin/bash."

          field :actor, Types::ActorType, null: false

          GUARDED = %i[uid_number gid_number home_directory login_shell].freeze

          def resolve(uuid:, profile_values: nil, **attributes)
            actor = actor!(uuid)
            needs!(:security, "changing someone's Linux account") if GUARDED.any? { |name| attributes.key?(name) && attributes[name] != actor[name] }
            filled = fill_profile(actor, profile_values)
            changing_email = attributes.key?(:email) && attributes[:email] != actor.email
            needs!(:security, "changing someone's email address") if changing_email
            previous = actor.email if changing_email && actor.email_verified_at.present?

            actor.trusted_rename = true
            actor.assign_attributes(attributes)
            actor.email_verified_at = nil if changing_email
            actor.phone_verified_at = nil if attributes.key?(:phone) && actor.phone_changed?

            save!(actor)

            audit!(Masks::Server::Event::ACTOR_UPDATED, actor: actor, changed: attributes.keys.map(&:to_s) + filled)
            audit!(Masks::Server::Event::EMAIL_CHANGED, actor: actor, previous: previous) if changing_email

            Verifications.open(actor: actor, journey: Masks::Server::Journey.manage(viewer)) if changing_email

            { actor: actor }
          end

          private

            def fill_profile(actor, values)
              return [] if values.nil?

              refuse!("profileValues maps each field to its value") unless values.is_a?(Hash)

              before = actor.profile_values || {}
              actor.fill_profile(values)
              changed = values.keys.map(&:to_s).reject { |key| before[key] == actor.profile_values[key] }
              needs!(:security, "changing someone's profile fields") if changed.any?

              changed
            end
        end
      end
    end
  end
end
