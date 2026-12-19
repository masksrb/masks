module Masks
  module Server
    module Notifications
      GROUPS = {
        "password" => [
          Event::PASSWORD_CHANGED,
          Event::PASSWORD_RESET_COMPLETED
        ],
        "factors" => [
          Event::PASSKEY_ADDED,
          Event::PASSKEY_REMOVED,
          Event::BACKUP_CODES_GENERATED,
          Event::BACKUP_CODE_SPENT,
          Event::AUTHENTICATOR_ENABLED,
          Event::AUTHENTICATOR_DISABLED,
          Event::EMAIL_CODES_ENABLED,
          Event::EMAIL_CODES_DISABLED,
          Event::TEXT_CODES_ENABLED,
          Event::TEXT_CODES_DISABLED,
          Event::RECOVERY_REQUESTED,
          Event::SECOND_FACTORS_RESET,
          Event::APP_PASSWORD_CREATED,
          Event::APP_PASSWORD_REVOKED,
          Event::SSH_KEY_ADDED,
          Event::SSH_KEY_REMOVED
        ],
        "sessions" => [
          Event::SESSION_STARTED,
          Event::SESSION_REVOKED,
          Event::SIGN_IN_RISKY,
          Event::DEVICE_BLOCKED
        ],
        "applications" => [
          Event::CONSENT_GRANTED,
          Event::CONNECTION_LINKED,
          Event::CONNECTION_UNLINKED,
          Event::DEVICE_CODE_APPROVED
        ],
        "account" => [
          Event::PHONE_CHANGED,
          Event::PHONE_REMOVED,
          Event::ACTOR_SCOPES_CHANGED,
          Event::ACCOUNT_EXPORTED
        ],
        "organizations" => [
          Event::MEMBERSHIP_ROLE_CHANGED,
          Event::MEMBERSHIP_REMOVED,
          Event::MEMBERSHIP_SUSPENDED
        ]
      }.freeze

      SELF_EVIDENT = GROUPS["organizations"]

      WARNS_PREVIOUS = [ Event::EMAIL_CHANGED ].freeze

      MAILED = GROUPS.values.flatten.freeze

      ALWAYS = [ Event::PASSWORD_CHANGED, Event::PASSWORD_RESET_COMPLETED, Event::SIGN_IN_RISKY ].freeze

      MUTABLE = (MAILED - ALWAYS).freeze

      ONCE_PER_DEVICE = [ Event::SESSION_STARTED ].freeze

      class << self
        def mailed?(action)
          MAILED.include?(action.to_s)
        end

        def always?(action)
          ALWAYS.include?(action.to_s)
        end

        def raised(event)
          return false unless mailed?(event.action) || WARNS_PREVIOUS.include?(event.action)
          return false unless event.actor_id && ActorMailer.deliverable?

          NotificationJob.perform_later(event.id, origin: Current.origin)
          true
        end

        def deliver(event)
          return warn_previous(event) if WARNS_PREVIOUS.include?(event.action)

          actor = event.actor

          return false unless mailable?(actor)
          return false unless actor.notified?(event.action)
          return false unless worth_saying?(event)

          ActorMailer.notification(actor, event, journey: Journey.new(kind: Journey::SYSTEM, client: event.client)).deliver_now

          true
        end

        def mailable?(actor)
          ActorMailer.deliverable? &&
            actor.present? &&
            actor.activated? &&
            actor.email.present? &&
            actor.email_verified_at.present?
        end

        def worth_saying?(event)
          return false if SELF_EVIDENT.include?(event.action) && event.by_id == event.actor_id && event.by_client_id.nil?
          return true unless ONCE_PER_DEVICE.include?(event.action)
          return true if event.device_id.nil?

          !Event.where(actor_id: event.actor_id, device_id: event.device_id, action: event.action)
                .where("id < ?", event.id)
                .exists?
        end

        def said(event)
          I18n.t("events.actions.#{event.action}", default: event.action)
        end

        def told(event, tenant_name)
          {
            tenant: tenant_name,
            nickname: event.actor&.identifier,
            client: event.client&.name,
            device: event.device&.label,
            by: event.doer,
            provider: provider_name(event),
            remaining: detail(event, "remaining"),
            passkey: detail(event, "passkey"),
            organization: event.organization&.name,
            role: detail(event, "now") || detail(event, "role"),
            was: detail(event, "was")
          }
        end

        def where(event)
          [ event.device&.label, event.ip_address, Locations.describe(event.ip_address) ].compact_blank.join(" · ")
        end

        def at(event, actor)
          zone = ActiveSupport::TimeZone[actor.zoneinfo.to_s] || ActiveSupport::TimeZone["UTC"]

          event.created_at.in_time_zone(zone)
        end

        private

          def warn_previous(event)
            previous = detail(event, "previous")

            return false if previous.blank? || event.actor.nil? || !ActorMailer.deliverable?

            journey = Journey.new(kind: Journey::SYSTEM, client: event.client)
            ActorMailer.notification(event.actor, event, journey: journey, to: previous).deliver_now

            true
          end

          def detail(event, key)
            (event.details || {})[key]
          end

          def provider_name(event)
            key = detail(event, "provider")

            key.presence && (Provider.find_by(key: key)&.name || key)
          end
      end
    end
  end
end
