module Masks
  module Server
    class Session < ApplicationRecord
      include TenantScoped

      LIFETIME = 14.days
      FRESHNESS = 15.minutes
      SEEN_EVERY = 1.minute

      belongs_to :actor
      belongs_to :device, optional: true
      has_many :saml_participations

      scope :unexpired, -> { where(revoked_at: nil).where("expires_at > ?", Time.current) }
      scope :live, -> {
        unexpired.where(
          Dialect.idle_within("last_seen_at", "idle_timeout"),
          Time.current
        )
      }

      attr_reader :secret, :seen_before

      class << self
        def start!(actor:, device: nil, user_agent: nil, ip_address: nil, amr: [], origin: nil, policy: nil,
                   first_factor: {}, authenticated_at: nil)
          secret = SecureRandom.urlsafe_base64(48)
          lifetime = policy&.session_lifetime&.seconds || LIFETIME
          now = Time.current

          session = create!(
            actor: actor,
            device: device,
            device_version: device&.version,
            digest: Digest::SHA256.hexdigest(secret),
            user_agent: user_agent,
            ip_address: ip_address,
            origin: origin.presence || Current.origin,
            authenticated_at: authenticated_at || now,
            last_seen_at: now,
            amr: Array(amr),
            first_factor: first_factor["factor"],
            provider_id: first_factor["provider_id"],
            passkey_id: first_factor["passkey_id"],
            expires_at: now + lifetime,
            idle_timeout: policy&.session_idle_timeout,
            bounded: policy.present? && policy.bounds_sessions?
          )

          session.instance_variable_set(:@secret, secret)
          actor.active!
          session
        end

        def resume(secret, device_public_id: nil, bound: true)
          return nil if secret.blank?

          session = unexpired.includes(:device).find_by(digest: Digest::SHA256.hexdigest(secret.to_s))

          return nil unless session&.bound?
          return nil if bound && session.device_id && session.device.public_id != device_public_id

          if session.idle?
            session.expire!
            return nil
          end

          session.seen!
        end
      end

      def first_factored_by
        { "factor" => first_factor, "provider_id" => provider_id, "passkey_id" => passkey_id }.compact
      end

      def first_factored!(held, at: nil)
        if at && at > authenticated_at
          self.authenticated_at = at
          self.longest_idle = 0
        end
        if held["factor"].present?
          assign_attributes(first_factor: held["factor"], provider_id: held["provider_id"], passkey_id: held["passkey_id"])
        end

        save! if changed?
      end

      def bound?
        device.nil? || device.carries?(self)
      end

      def relying_parties
        Client
          .where(id: Token.where(session_id: id).select(:client_id))
          .where.not(backchannel_logout_uri: [ nil, "" ])
          .distinct
      end

      def idle?(now = Time.current)
        idle_timeout.present? && last_seen_at.present? && last_seen_at <= now - idle_timeout.seconds
      end

      def idle_for(now = Time.current)
        now - (seen_before || last_seen_at || authenticated_at)
      end

      def idled_past?(limit, now = Time.current)
        [ idle_for(now), longest_idle ].max > limit
      end

      def seen!(now = Time.current)
        @seen_before = last_seen_at

        if last_seen_at.nil? || last_seen_at <= now - SEEN_EVERY
          gap = last_seen_at ? (now - last_seen_at).floor : 0

          update_columns(last_seen_at: now, longest_idle: [ longest_idle, gap ].max)
        end

        self
      end

      def live?(now = Time.current)
        revoked_at.nil? && expires_at > now && !idle?(now)
      end

      def expire!
        return true if revoked_at.present?

        revoke!
        Event.record!(Event::SESSION_EXPIRED, actor: actor, by: nil, device: device, reason: "idle")

        true
      end

      def multi_factored?
        Array(amr).include?(Issuer::MULTI_FACTOR) || !actor.second_factor?
      end

      def complete?
        !second_factor_skipped?
      end

      def fresh?
        authenticated_at.present? && authenticated_at > FRESHNESS.ago
      end

      def revoke!
        return true if revoked_at.present?

        update!(revoked_at: Time.current)
        BackchannelLogout.announce(self)

        true
      end
    end
  end
end
