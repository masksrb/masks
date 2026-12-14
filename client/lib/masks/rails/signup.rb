require "active_model"

module Masks
  module Rails
    class Signup
      include ActiveModel::Model
      include ActiveModel::Attributes

      FIELDS = %w[email nickname name phone password].freeze

      FIELDS.each { |field| attribute field, :string }

      attr_reader :result

      def fields
        FIELDS.to_h { |field| [ field.to_sym, public_send(field).presence ] }.compact
      end

      def sign_up(session, sign_in: true)
        @result = session.sign_up(**fields, sign_in: sign_in)

        true
      rescue Masks::Client::Refused => refused
        refused!(refused.refusals.presence || [ { "reason" => "unavailable" } ])

        false
      end

      def refused!(refusals)
        refusals.each do |held|
          reason = held["reason"].to_s
          field = held["field"].to_s
          attribute = FIELDS.include?(field) ? field.to_sym : :base

          errors.add(attribute, reason.to_sym, message: I18n.t("masks.signup.#{reason}", default: reason.tr("-", " ")))
        end
      end

      def refusals
        errors.map { |error| { "field" => (error.attribute.to_s unless error.attribute == :base), "reason" => error.type.to_s }.compact }
      end

      def signed_up?
        !result.nil?
      end

      def status
        result&.status
      end

      def subject
        result&.subject
      end

      def session_transfer_token
        result&.session_transfer_token
      end
    end
  end
end
