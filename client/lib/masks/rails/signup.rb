require "active_model"

module Masks
  module Rails
    class Signup
      include ActiveModel::Model
      include ActiveModel::Attributes

      FIELDS = %w[email nickname name phone password].freeze

      FIELDS.each { |field| attribute field, :string }

      attr_reader :result

      delegate :status, :subject, :session_transfer_token, to: :result, allow_nil: true

      def fields
        FIELDS.to_h { |field| [ field.to_sym, value_of(field) ] }.compact
      end

      def sign_up(session, sign_in: true)
        @result = session.sign_up(**fields, sign_in: sign_in)

        true
      rescue Masks::Client::Refused => refused
        @refusals = refused.refusals.presence || [ { "reason" => refused.code } ]

        if refused.refusals.empty?
          ::Rails.logger.warn("masks: signup refused: #{refused.code}: #{refused.description}")
        end

        @refusals.each do |held|
          errors.add(attribute_for(held["field"]), held["reason"].to_sym, message: message_for(held["reason"], refused))
        end

        false
      end

      def refusals
        @refusals || []
      end

      private

        def value_of(field)
          held = public_send(field)

          field == "password" ? (held unless held.to_s.empty?) : held.presence
        end

        def attribute_for(field)
          FIELDS.include?(field.to_s) ? field.to_sym : :base
        end

        def message_for(reason, refused)
          fallback = refused.refusals.empty? ? refused.description : reason.tr("-", " ")

          I18n.t("masks.signup.#{reason}", default: fallback)
        end
    end
  end
end
