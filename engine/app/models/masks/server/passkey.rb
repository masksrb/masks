module Masks
  module Server
    class Passkey < ApplicationRecord
      include TenantScoped

      class Refused < StandardError
        attr_reader :reason

        def initialize(reason)
          @reason = reason
          super
        end
      end

      MAX_PER_ACTOR = 20
      SIGN_COUNT_CEILING = (2**32) - 1

      belongs_to :actor
      belongs_to :authenticator, primary_key: :aaguid, foreign_key: :aaguid, optional: true

      validates :external_id, :public_key, presence: true
      NAME_LIMIT = 64

      validates :name, length: { maximum: NAME_LIMIT }
      normalizes :name, with: ->(value) { value.to_s.strip.presence }
      validates :external_id, uniqueness: { scope: :tenant_id }
      validates :sign_count, numericality: {
        only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: SIGN_COUNT_CEILING
      }

      scope :newest_first, -> { order(created_at: :desc) }
      scope :discoverable, -> { where(discoverable: true) }

      def self.crowded?(actor)
        where(actor_id: actor.id).count >= MAX_PER_ACTOR
      end

      def self.register!(actor:, enrollment:, policy:, name: nil)
        passkey = new(
          actor: actor,
          name: name,
          external_id: enrollment.id,
          public_key: enrollment.public_key,
          sign_count: enrollment.sign_count,
          aaguid: enrollment.aaguid,
          attested: enrollment.attested?,
          discoverable: enrollment.user_verified?,
          user_verified: enrollment.user_verified?
        )
        refusal = policy.passkey_refusal(passkey)

        raise Refused, refusal if refusal

        passkey.save!
        Event.record!(Event::PASSKEY_ADDED, actor: actor, passkey: passkey.name)
        passkey
      end

      def used!(sign_count, user_verified:)
        update!(
          sign_count: [ sign_count.to_i, self.sign_count ].max,
          user_verified: user_verified,
          last_used_at: Time.current
        )
      end

      def label
        name.presence || authenticator&.name.presence || "Passkey"
      end

      def icon
        authenticator&.icon
      end

      def compromised?
        authenticator&.compromised? || false
      end

      def compromise
        authenticator&.compromise
      end

      def cloned?(reported)
        reported.to_i.positive? && sign_count.positive? && reported.to_i <= sign_count
      end
    end
  end
end
