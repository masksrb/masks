module Masks
  module Server
    class Sender < ApplicationRecord
      class Failed < StandardError; end

      include TenantScoped
      include Archivable

      Field = Data.define(:key, :label, :type, :secret, :required, :options, :default, :hint)

      MAIL = "mail".freeze
      SMS = "sms".freeze
      KINDS = [ MAIL, SMS ].freeze

      self.inheritance_column = "service"

      encrypts :secrets

      validates :key, presence: true,
                      uniqueness: { scope: :tenant_id },
                      format: { with: /\A[a-z0-9][a-z0-9-]*\z/ }
      validates :name, presence: true
      validates :kind, inclusion: { in: KINDS }
      validate :fields_are_filled
      validate :options_are_offered

      before_validation { self.kind = self.class.kind }
      before_save :demote_other_primaries, if: -> { primary && archived_at.nil? }

      class << self
        attr_writer :kind, :label

        def kind
          @kind || superclass.try(:kind)
        end

        def label
          @label || service.titleize
        end

        def service
          name.demodulize.underscore
        end

        def field(key, label:, type: :string, secret: false, required: true, options: nil, default: nil, hint: nil)
          own_fields << Field.new(key.to_s, label, type.to_s, secret, required, options, default, hint)
        end

        def fields
          (superclass.respond_to?(:fields) ? superclass.fields : []) + own_fields
        end

        def own_fields
          @own_fields ||= []
        end

        def services
          built_in_services + Extensions.senders.map { |name| registered_service(name) }
        end

        def built_in_services
          [
            Senders::Resend, Senders::Postmark, Senders::SendGrid, Senders::Mailgun, Senders::Brevo,
            Senders::AmazonSes, Senders::Gmail, Senders::Smtp,
            Senders::Twilio, Senders::Vonage, Senders::Plivo, Senders::Telnyx, Senders::Sinch,
            Senders::MessageBird, Senders::Infobip, Senders::Sns, Senders::ClickSend,
            (Senders::SmsLog if ::Rails.env.local?)
          ].compact
        end

        def registered_service(name)
          klass = Extensions.resolve(name, Senders::Mail, Senders::Sms)

          if built_in_services.any? { |held| held.service == klass.service }
            raise Extensions::Invalid, "#{name} is the sender service #{klass.service}, which masks already has. Rename the class."
          end

          klass
        end

        def service_for(name)
          services.find { |klass| klass.service == name.to_s }
        end

        def sti_name
          service
        end

        def find_sti_class(service)
          service_for(service) || raise(ActiveRecord::SubclassNotFound, "no sender service called #{service}")
        end

        def primary(kind)
          active.find_by(kind: kind, primary: true)
        end
      end

      def service
        self.class.service
      end

      def [](key)
        field = self.class.fields.find { |held| held.key == key.to_s }
        return nil if field.nil?

        value = field.secret ? secret_values[field.key] : (settings || {})[field.key]

        value.nil? ? field.default : value
      end

      def configure(values)
        values = (values || {}).to_h.stringify_keys
        plain = (settings || {}).dup
        hidden = secret_values.dup

        self.class.fields.each do |field|
          next unless values.key?(field.key)

          value = cast(field, values[field.key])

          if field.secret
            next if value.blank?

            hidden[field.key] = value
          else
            plain[field.key] = value
          end
        end

        self.settings = plain
        self.secrets = hidden.to_json
        self
      end

      def secrets_held
        self.class.fields.select { |field| field.secret && secret_values[field.key].present? }.map(&:key)
      end

      def public_settings
        self.class.fields.reject(&:secret).to_h { |field| [ field.key, self[field.key] ] }
      end

      def deliver_test(to, journey:)
        raise NotImplementedError
      end

      private

        def demote_other_primaries
          self.class.base_class.active.where(kind: kind, primary: true).where.not(id: id).update_all(primary: false)
        end

        def secret_values
          @secret_values = nil if @secret_source != secrets
          @secret_source = secrets
          @secret_values ||= secrets.present? ? JSON.parse(secrets) : {}
        rescue JSON::ParserError
          {}
        end

        def cast(field, value)
          case field.type
          when "boolean" then ActiveModel::Type::Boolean.new.cast(value) || false
          when "integer" then value.presence && value.to_i
          else value.to_s.strip.presence
          end
        end

        def fields_are_filled
          self.class.fields.each do |field|
            next unless field.required
            next if field.type == "boolean"

            errors.add(:base, "#{field.label} is required") if self[field.key].blank?
          end
        end

        def options_are_offered
          self.class.fields.each do |field|
            next if field.options.nil? || self[field.key].blank?

            errors.add(:base, "#{field.label} must be one of #{field.options.join(', ')}") unless
              field.options.include?(self[field.key])
          end
        end
    end
  end
end
