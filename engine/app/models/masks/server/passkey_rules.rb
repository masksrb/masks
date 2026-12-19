module Masks
  module Server
    module PasskeyRules
      extend ActiveSupport::Concern

      COMPROMISED = "passkey-compromised".freeze
      UNATTESTED = "passkey-unattested".freeze
      UNLISTED = "passkey-model-refused".freeze
      REFUSALS = [ COMPROMISED, UNATTESTED, UNLISTED ].freeze

      AAGUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
      NO_MODEL = "00000000-0000-0000-0000-000000000000".freeze
      GUARDED = %w[passkey_attestation passkey_models refuse_compromised_passkeys first_factors archived_at].freeze

      included do
        normalizes :passkey_models, with: ->(held) {
          Array(held).map { |one| one.to_s.strip.downcase }.reject(&:empty?).uniq
        }

        validate :passkey_models_are_models
        validate :a_manager_keeps_a_way_in
      end

      def attests_passkeys?
        passkey_attestation || passkey_models.any?
      end

      def passkey_rules?
        attests_passkeys? || refuse_compromised_passkeys
      end

      def passkey_refusal(passkey)
        return COMPROMISED if refuse_compromised_passkeys && passkey.compromised?
        return UNLISTED if passkey_models.any? && !(passkey.attested? && passkey_models.include?(passkey.aaguid))

        UNATTESTED if passkey_attestation && !passkey.attested?
      end

      def accepts_passkey?(passkey)
        passkey_refusal(passkey).nil?
      end

      def passkey_model_names
        return [] if passkey_models.empty?

        known = Authenticator.where(aaguid: passkey_models).pluck(:aaguid, :name).to_h

        passkey_models.map { |aaguid| known[aaguid] || aaguid }
      end

      private

        def passkey_models_are_models
          strange = Array(passkey_models).reject { |one| one.match?(AAGUID) && one != NO_MODEL }

          errors.add(:passkey_models, "must be AAGUIDs, and #{strange.join(', ')} is not one") if strange.any?
        end

        def a_manager_keeps_a_way_in
          return unless persisted? && passkey_rules? && !archived? && changes.keys.intersect?(GUARDED)
          return unless PasskeyLockout.governs_managers?(self)
          return unless PasskeyLockout.new(self).every_manager?

          errors.add(:base, PasskeyLockout.refusal)
        end
    end
  end
end
