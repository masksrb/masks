module Masks
  module Server
    class Event < ApplicationRecord
      include TenantScoped

      RETENTION = 180.days
      LIMIT = 50
      CEILING = 250
      AGENT_LIMIT = 500

      SESSION_STARTED = "session.started".freeze
      SESSION_ENDED = "session.ended".freeze
      SESSION_REVOKED = "session.revoked".freeze
      SESSION_EXPIRED = "session.expired".freeze
      SESSION_TRANSFERRED = "session.transferred".freeze
      LOGOUT_UNDELIVERED = "logout.undelivered".freeze
      LOGIN_REFUSED = "login.refused".freeze
      LIMIT_REACHED = "limit.reached".freeze

      ACCOUNT_CREATED = "account.created".freeze
      ACCOUNT_EXPORTED = "account.exported".freeze
      NOTIFICATIONS_CHANGED = "notifications.changed".freeze
      INVITATION_SENT = "invitation.sent".freeze
      INVITATION_ACCEPTED = "invitation.accepted".freeze

      PASSWORD_CHANGED = "password.changed".freeze
      PASSWORD_RESET_REQUESTED = "password.reset_requested".freeze
      PASSWORD_RESET_COMPLETED = "password.reset_completed".freeze

      EMAIL_VERIFICATION_SENT = "email.verification_sent".freeze
      EMAIL_VERIFIED = "email.verified".freeze
      PHONE_VERIFICATION_SENT = "phone.verification_sent".freeze
      PHONE_VERIFIED = "phone.verified".freeze
      EMAIL_CHANGED = "email.changed".freeze
      PHONE_CHANGED = "phone.changed".freeze
      PHONE_REMOVED = "phone.removed".freeze
      APPROVAL_REQUESTED = "approval.requested".freeze
      ACTOR_APPROVED = "actor.approved".freeze

      PASSKEY_ADDED = "passkey.added".freeze
      PASSKEY_REMOVED = "passkey.removed".freeze
      PASSKEY_RENAMED = "passkey.renamed".freeze
      BACKUP_CODES_GENERATED = "backup_codes.generated".freeze
      BACKUP_CODE_SPENT = "backup_code.spent".freeze
      AUTHENTICATOR_ENABLED = "authenticator.enabled".freeze
      AUTHENTICATOR_DISABLED = "authenticator.disabled".freeze
      EMAIL_CODES_ENABLED = "email_codes.enabled".freeze
      EMAIL_CODES_DISABLED = "email_codes.disabled".freeze
      TEXT_CODES_ENABLED = "text_codes.enabled".freeze
      TEXT_CODES_DISABLED = "text_codes.disabled".freeze
      RECOVERY_REQUESTED = "recovery.requested".freeze
      RECOVERY_DISMISSED = "recovery.dismissed".freeze
      SECOND_FACTORS_RESET = "second_factors.reset".freeze
      GROUP_CREATED = "group.created".freeze
      GROUP_DELETED = "group.deleted".freeze
      GROUP_JOINED = "group.member_added".freeze
      GROUP_LEFT = "group.member_removed".freeze
      ACCESS_REQUESTED = "access.requested".freeze
      ACCESS_GRANTED = "access.granted".freeze
      ACCESS_DECLINED = "access.declined".freeze
      GROUP_REFRESHED = "group.refreshed".freeze

      DEVICE_CODE_ISSUED = "device_code.issued".freeze
      DEVICE_CODE_APPROVED = "device_code.approved".freeze
      DEVICE_CODE_REFUSED = "device_code.refused".freeze

      DEVICE_TRUSTED = "device.trusted".freeze
      SIGN_IN_APPROVED = "sign_in.approved".freeze
      SIGN_IN_DENIED = "sign_in.denied".freeze
      SIGN_IN_RISKY = "sign_in.risky".freeze
      DEVICE_NAMED = "device.named".freeze
      DEVICE_FORGOTTEN = "device.forgotten".freeze
      DEVICE_BLOCKED = "device.blocked".freeze
      DEVICE_UNBLOCKED = "device.unblocked".freeze

      AVATAR_UPLOADED = "avatar.uploaded".freeze
      AVATAR_REMOVED = "avatar.removed".freeze

      CONSENT_GRANTED = "consent.granted".freeze
      CONSENT_REVOKED = "consent.revoked".freeze
      CONNECTION_LINKED = "connection.linked".freeze
      CONNECTION_UNLINKED = "connection.unlinked".freeze
      CONNECTION_SIGNED_IN = "connection.signed_in".freeze
      CONNECTION_REFUSED = "connection.refused".freeze
      DELEGATION_GRANTED = "delegation.granted".freeze
      DELEGATION_RELEASED = "delegation.released".freeze
      DELEGATION_REFUSED = "delegation.refused".freeze
      DELEGATION_REVOKED = "delegation.revoked".freeze
      EXCHANGE_GRANTED = "exchange.granted".freeze
      EXCHANGE_REFUSED = "exchange.refused".freeze

      ACTOR_CREATED = "actor.created".freeze
      ACTOR_PROVISIONED = "actor.provisioned".freeze
      ACTOR_UPDATED = "actor.updated".freeze
      ACTOR_DELETED = "actor.deleted".freeze
      ACTOR_SCOPES_CHANGED = "actor.scopes_changed".freeze
      ACTOR_SIGNED_OUT = "actor.signed_out".freeze
      ACTOR_SUSPENDED = "actor.suspended".freeze
      ACTOR_RESTORED = "actor.restored".freeze
      ACTOR_IDLE_WARNED = "actor.idle_warned".freeze
      PROVISIONING_TOKEN_ISSUED = "provisioning_token.issued".freeze
      PROVISIONING_TOKEN_REVOKED = "provisioning_token.revoked".freeze
      LDAP_CREDENTIAL_ISSUED = "ldap_credential.issued".freeze
      LDAP_CREDENTIAL_REVOKED = "ldap_credential.revoked".freeze
      LDAP_BOUND = "ldap.bound".freeze
      APP_PASSWORD_CREATED = "app_password.created".freeze
      APP_PASSWORD_USED = "app_password.used".freeze
      APP_PASSWORD_REVOKED = "app_password.revoked".freeze
      SSH_KEY_ADDED = "ssh_key.added".freeze
      SSH_KEY_REMOVED = "ssh_key.removed".freeze
      APPROVAL_KEY_ADDED = "approval_key.added".freeze
      APPROVAL_KEY_USED = "approval_key.used".freeze

      CLIENT_CREATED = "client.created".freeze
      CLIENT_REGISTERED = "client.registered".freeze
      CLIENT_APPROVED = "client.approved".freeze
      CLIENT_UPDATED = "client.updated".freeze
      CLIENT_ARCHIVED = "client.archived".freeze
      CLIENT_RESTORED = "client.restored".freeze
      CLIENT_SECRET_ROTATED = "client.secret_rotated".freeze
      CLIENT_LOGO_REFUSED = "client.logo_refused".freeze
      CLIENT_ENROLLMENT_ISSUED = "client.enrollment_issued".freeze
      CLIENT_ENROLLED = "client.enrolled".freeze
      CLIENT_UNENROLLED = "client.unenrolled".freeze

      TOKEN_REVOKED = "token.revoked".freeze
      SAML_ASSERTED = "saml.asserted".freeze
      REFRESH_REUSED = "refresh.reused".freeze

      SIGNING_KEY_STAGED = "signing_key.staged".freeze
      SIGNING_KEY_ROTATED = "signing_key.rotated".freeze
      SIGNING_KEY_ACTIVATED = "signing_key.activated".freeze
      SIGNING_KEY_DISCARDED = "signing_key.discarded".freeze

      PROFILE_FIELD_CREATED = "profile_field.created".freeze
      PROFILE_FIELD_UPDATED = "profile_field.updated".freeze
      PROFILE_FIELD_DELETED = "profile_field.deleted".freeze
      NAMESPACE_RELEASED = "namespace.released".freeze
      PROVIDER_CREATED = "provider.created".freeze
      PROVIDER_UPDATED = "provider.updated".freeze
      PROVIDER_ARCHIVED = "provider.archived".freeze
      TENANT_UPDATED = "tenant.updated".freeze
      TENANT_EXPORTED = "tenant.exported".freeze
      TENANT_IMPORTED = "tenant.imported".freeze
      SIGN_IN_POLICY_CREATED = "sign_in_policy.created".freeze
      SIGN_IN_POLICY_UPDATED = "sign_in_policy.updated".freeze
      SIGN_IN_POLICY_ARCHIVED = "sign_in_policy.archived".freeze
      SENDER_CREATED = "sender.created".freeze
      SENDER_UPDATED = "sender.updated".freeze
      SENDER_ARCHIVED = "sender.archived".freeze
      SENDER_TESTED = "sender.tested".freeze
      EVENTS_EXPORTED = "events.exported".freeze

      STREAM_CREATED = "stream.created".freeze
      STREAM_UPDATED = "stream.updated".freeze
      MAIL_TEMPLATE_UPDATED = "mail_template.updated".freeze
      STREAM_ARCHIVED = "stream.archived".freeze
      STREAM_SECRET_ROTATED = "stream.secret_rotated".freeze
      STREAM_TESTED = "stream.tested".freeze
      STREAM_FAILED = "stream.failed".freeze

      SIGNAL_STREAM_CREATED = "signal_stream.created".freeze
      SIGNAL_STREAM_UPDATED = "signal_stream.updated".freeze
      SIGNAL_STREAM_DELETED = "signal_stream.deleted".freeze
      SIGNAL_UNDELIVERED = "signal.undelivered".freeze
      TEXT_UNDELIVERED = "text.undelivered".freeze
      SIGNAL_RECEIVED = "signal.received".freeze

      ORGANIZATION_CREATED = "organization.created".freeze
      ORGANIZATION_UPDATED = "organization.updated".freeze
      ORGANIZATION_ARCHIVED = "organization.archived".freeze
      MEMBERSHIP_ADDED = "membership.added".freeze
      MEMBERSHIP_ROLE_CHANGED = "membership.role_changed".freeze
      MEMBERSHIP_REMOVED = "membership.removed".freeze
      MEMBERSHIP_ACCEPTED = "membership.accepted".freeze
      MEMBERSHIP_ROLE_KEPT = "membership.role_kept".freeze
      MEMBERSHIP_SUSPENDED = "membership.suspended".freeze
      ORGANIZATION_OWNERLESS = "organization.ownerless".freeze
      MEMBERSHIP_RESENT = "membership.resent".freeze
      MEMBERSHIP_EXPIRED = "membership.expired".freeze

      DOMAIN_CLAIMED = "domain.claimed".freeze
      DOMAIN_VERIFIED = "domain.verified".freeze
      DOMAIN_RELEASED = "domain.released".freeze
      CUSTOM_DOMAIN_SERVED = "custom_domain.served".freeze
      CUSTOM_DOMAIN_STOPPED = "custom_domain.stopped".freeze

      JOB_FAILED = "job.failed".freeze
      HEALTH_FAILING = "health.failing".freeze
      HEALTH_RECOVERED = "health.recovered".freeze
      RELEASE_AVAILABLE = "release.available".freeze

      GRAVE = [
        LOGIN_REFUSED, LIMIT_REACHED, LOGOUT_UNDELIVERED, REFRESH_REUSED, STREAM_FAILED,
        DEVICE_BLOCKED, ACTOR_DELETED, AUTHENTICATOR_DISABLED, CONNECTION_REFUSED, DELEGATION_REFUSED,
        EXCHANGE_REFUSED, SIGN_IN_RISKY, SIGNAL_UNDELIVERED, TEXT_UNDELIVERED, SIGNAL_RECEIVED, MEMBERSHIP_ROLE_KEPT,
        ORGANIZATION_OWNERLESS, JOB_FAILED, HEALTH_FAILING
      ].freeze

      ACTIONS = constants(false).filter_map do |name|
        value = const_get(name)
        value if value.is_a?(String) && value.include?(".")
      end.freeze

      belongs_to :actor, optional: true
      belongs_to :by, class_name: "Actor", optional: true
      belongs_to :by_client, class_name: "Client", optional: true
      belongs_to :client, optional: true
      belongs_to :device, optional: true
      belongs_to :organization, optional: true

      validates :action, inclusion: { in: ACTIONS }

      include Paged

      after_create_commit :raise_notification

      class << self
        def record!(action, actor: nil, by: :subject, client: nil, device: :ambient,
                    ip_address: :ambient, user_agent: :ambient, organization: :ambient, **details)
          create!(
            action: action,
            actor: actor,
            by: by_actor(by, actor),
            by_client: Current.acting_client,
            client: client,
            organization: organization_for(organization),
            device: device == :ambient ? Current.device : device,
            ip_address: ip_address == :ambient ? Current.ip_address : ip_address,
            user_agent: clip(user_agent == :ambient ? Current.user_agent : user_agent),
            details: details.compact.deep_stringify_keys
          )
        end

        def by_actor(by, actor)
          return (actor unless Current.acting_client) if by == :subject

          by
        end

        def organization_for(held)
          case held
          when :ambient then Current.organization
          when Organization, nil then held
          else Organization.find_by(key: held.to_s)
          end
        end

        def clip(value)
          value.presence && value.to_s.truncate(AGENT_LIMIT)
        end

        def bounded(limit)
          [ limit.presence&.to_i || LIMIT, CEILING ].min
        end
      end

      def exported(tenant = self.tenant)
        {
          id: id,
          tenant: tenant.subdomain,
          action: action,
          created_at: created_at.utc.iso8601(3),
          actor: actor&.uuid,
          by: by&.uuid,
          by_client: by_client&.client_id,
          client: client&.client_id,
          organization: organization&.key,
          ip_address: ip_address,
          user_agent: user_agent,
          details: details
        }
      end

      def doer
        by&.identifier || by_client&.name
      end

      def readonly?
        persisted?
      end

      def notification
        "#{action}#{Server::NOTIFIED}"
      end

      def instrument
        return unless ActiveSupport::Notifications.notifier.listening?(notification)

        ActiveSupport::Notifications.instrument(notification, exported.merge(record: self))
      rescue StandardError => e
        ::Rails.error.report(e, handled: true, severity: :error, source: "masks", context: { event: action, id: id })
      end

      private

        def raise_notification
          Notifications.raised(self)
          EventStream.raised(self)
          SignalStream.raised(self)
          instrument
        end
    end
  end
end
