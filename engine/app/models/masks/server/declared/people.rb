module Masks
  module Server
    class Declared
      module People
        GROUP_SOURCES = %w[source rule provider_id upstream_group parent_labels].freeze

        private

          def apply_field(key, given)
            known!(given, Keys::FIELD, "field #{key}")

            field = ProfileField.find_or_initialize_by(key: key)
            start_over(field, %w[description multiple self_service])
            field.assign_attributes(given)
            field.name = key.humanize if field.name.blank?

            naming("field #{key}") { field.save! }
          end

          def apply_people
            managers.each { |email, manager| apply_manager(email, manager) }
            each_in("actors") { |nickname, actor| apply_actor(nickname, actor) }
          end

          def managers
            case (given = declared["managers"])
            when nil then {}
            when Array then given.to_h { |email| [ email.to_s, {} ] }
            when Hash then given.to_h { |email, manager| [ email.to_s, manager || {} ] }
            else raise Invalid, "managers must be a list of emails, or a mapping from each email to its settings"
            end
          end

          def apply_manager(email, given)
            where = "manager #{email}"
            known!(given, Keys::MANAGER, where)
            refuse_credentials!(given, where)

            naming(where) do
              actor = Actor.locate(email)

              if actor.nil?
                actor = open_account(email: email, nickname: given["nickname"] || nickname_from(email), scopes: Scopes::STANDARD + [ Scopes::MANAGE ])
              else
                grant(actor, Scopes::MANAGE)
              end

              describe_person(actor, given)
              settle_person(actor, given)
            end
          end

          def apply_actor(nickname, given)
            where = "actor #{nickname}"
            known!(given, Keys::ACTOR, where)
            refuse_credentials!(given, where)

            naming(where) do
              actor = Actor.locate(nickname)

              if actor.nil?
                actor = open_account(nickname: nickname, email: given["email"], scopes: given["scopes"])
              else
                actor.update!(email: given["email"]) if given["email"].present? && actor.email.blank?
                grant(actor, given["scopes"]) if given["scopes"].present?
              end

              describe_person(actor, given)
              settle_person(actor, given)
            end
          end

          def refuse_credentials!(given, where)
            return if source.trusted? || !given.keys.map(&:to_s).intersect?(Keys::CREDENTIALS)

            raise Invalid, "#{where}: an imported file holds no password or authenticator app secret. Each new account gets an invitation link"
          end

          def open_account(**attributes)
            actor = Actor.invite!(**attributes)
            Event.record!(Event::ACCOUNT_CREATED, actor: actor, by: Current.actor, declared: true)

            actor
          end

          def grant(actor, scopes)
            held = actor.scope_list
            actor.grant!(scopes)
            added = actor.scope_list - held

            remark("#{named(actor)} gets the permissions #{Scopes.join(added)}.") if added.any?
          end

          def describe_person(actor, given)
            raise Invalid, "#{named(actor)}: fields must be a mapping" unless given["fields"].nil? || given["fields"].is_a?(Hash)

            actor.fill_profile(given["fields"]) if given["fields"].present?
            actor.assign_attributes(given.slice(*Keys::POSIX))
            remark("#{named(actor)} gets new profile values or Linux ids.") if actor.changed?
            actor.save! if actor.changed?

            Array(given["ssh_keys"]).each do |text|
              held = SshKey.add!(actor: actor, text: text)
              Event.record!(Event::SSH_KEY_ADDED, actor: actor, by: Current.actor, name: held.name, fingerprint: held.fingerprint, declared: true)
              remark("#{named(actor)} gets the SSH key #{held.name}.")
            rescue SshKey::Refused => e
              raise Invalid, "#{named(actor)}: #{e.message}" unless e.reason == "held"
            end
          end

          def settle_person(actor, given)
            return if seed_credentials(actor, given) || actor.activated?

            open = Invitation.where(actor_id: actor.id).live.order(:expires_at).last
            return tell("#{named(actor)} holds an invitation until #{open.expires_at.to_fs(:long)}.") if open

            invitation = Invitation.open!(actor: actor)
            Event.record!(Event::INVITATION_SENT, actor: actor, by: Current.actor, email: actor.email, declared: true)

            tell("#{named(actor)} sets a password at #{invitation_link(invitation)} within " \
                 "#{ActiveSupport::Duration.build(Invitation.lifetime(tenant)).inspect}. The link is not shown again.",
                 preview: "#{named(actor)} gets an invitation link.")
          end

          def seed_credentials(actor, given)
            password = credential(given, "password", actor)
            otp_secret = credential(given, "otp_secret", actor)
            granted = []

            if password && !actor.activated?
              if Tenant.pins_origin? && tenant.public_origin.nil?
                raise Invalid, "#{named(actor)} has a seeded password, so set config.masks.public_origin_template to " \
                               "the address masks answers at, which is what the setup screen would have kept"
              end

              refusal = Passwords.refusal(password, SignInPolicy.for(tenant: tenant))
              raise Invalid, "manager #{actor.email}: the sign-in policy refuses the seeded password (#{refusal})" if refusal

              actor.activate!(password, verifying_email: true)
              tenant.set_up!
              granted << "the seeded password"
            end

            if otp_secret && !actor.second_factor?
              ROTP::Base32.decode(otp_secret)
              actor.update!(otp_secret: otp_secret, otp_enabled_at: Time.current)
              granted << "the seeded authenticator app"
            end

            return false if granted.empty?

            tell("#{named(actor)} signs in with #{granted.to_sentence}.")
            true
          rescue ROTP::Base32::Base32Error
            raise Invalid, "#{named(actor)}: otp_secret is not base32"
          end

          def credential(given, name, actor)
            return given[name] if given[name].present?

            variable = given["#{name}_env"]
            return nil if variable.blank?

            ENV[variable].presence || raise(Invalid, "#{variable} holds no #{name.tr('_', ' ')} for #{named(actor)}")
          end

          def named(actor)
            actor.email.presence || actor.identifier
          end

          def nickname_from(email)
            local = email.to_s.split("@").first.to_s.downcase.gsub(/[^a-z0-9._-]/, "").sub(/\A[._-]+/, "")

            local.presence || raise(Invalid, "manager #{email} needs a nickname, because none can be made from the address")
          end

          def invitation_link(invitation)
            origin = tenant.public_origin
            return invitation.url(origin) if origin.present?

            mount = WellKnown.mount_paths(::Rails.application.routes).first.to_s

            "#{mount}/#{Invitation.path}/#{invitation.secret}"
          end

          def apply_groups
            each_in("groups") { |key, group| start_group(key, group) }
            each_in("groups") { |key, group| fill_group(key, group) }
          end

          def start_group(key, given)
            known!(given, Keys::GROUP, "group #{key}")

            group = Group.find_or_initialize_by(key: key.downcase)
            created = group.new_record?
            group.gid_number = given["gid_number"] if given["gid_number"]
            group.name = given["name"] || group.name || key.humanize

            naming("group #{key}") { group.save! }
            Event.record!(Event::GROUP_CREATED, by: Current.actor, group: group.key, declared: true) if created
          end

          def fill_group(key, given)
            where = "group #{key}"
            group = Group.find_by!(key: key.downcase)

            start_over(group, GROUP_SOURCES)
            group.assign_attributes(given.slice("source", "rule", "upstream_group", "parent_labels"))
            group.provider = named_provider(given["provider"], where) if given.key?("provider")
            naming(where) { group.save! } if group.changed?

            Array(given["members"]).each do |identifier|
              actor = Actor.locate(identifier) || raise(Invalid, "#{where} names #{identifier}, who has no account")
              member = group.add!(actor, by: Current.actor)
              remark("#{named(actor)} joins the group #{group.key}.") if member.previously_new_record?
            end
          end
      end
    end
  end
end
