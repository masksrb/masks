module Masks
  module Server
    class EventNotes
      UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
      TIME = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/
      WORD = /\A[a-z0-9_]+\z/
      PATH = %r{\A[a-z0-9_]+(?:/[a-z0-9_]+)+\z}
      IMPLIED = %w[mfa user].freeze
      UNLABELED = %w[check summary].freeze
      WORDED = %w[amr factor via source limit reason initiated changed muted unmuted].freeze

      def initialize(event)
        @event = event
        @details = event.details || {}
      end

      def to_a
        @details.filter_map do |key, value|
          next if blank?(value) || shown?(key, value)

          said = phrase(key, value)

          UNLABELED.include?(key) ? said : I18n.t("events.detail", label: label(key), value: said)
        end
      end

      private

        def blank?(value)
          value.nil? || value == "" || value == [] || value == {}
        end

        def shown?(key, value)
          key == "name" && [ @event.client&.name, @event.organization&.name ].include?(value)
        end

        def label(key)
          I18n.t("events.details.#{key}", default: key.humanize)
        end

        def phrase(key, value)
          case value
          when Array then list(key, value)
          when Hash then value.map { |inner, said| "#{inner.to_s.humanize(capitalize: false)} #{said}" }.join(", ")
          when true, false then I18n.t("events.values.#{value ? 'yes' : 'no'}")
          else word(key, value.to_s)
          end
        end

        def list(key, values)
          values = values.map(&:to_s)
          values -= IMPLIED if key == "amr" && (values - IMPLIED).any?

          values.map { |value| word(key, value) }.uniq.to_sentence
        end

        def word(key, value)
          return check(value) if key == "check"
          return outcome(value) if key == "summary"
          return time(value) if value.match?(TIME)
          return "#{value[0, 8]}…" if value.match?(UUID)
          return value.split("/").last.tr("_", " ") if key == "kind" && value.match?(PATH)
          return I18n.t("events.values.#{key}.#{value}", default: value.tr("_", " ")) if WORDED.include?(key) && value.match?(WORD)

          value
        end

        def time(value)
          I18n.l(Time.zone.parse(value), format: :long)
        rescue ArgumentError
          value
        end

        def check(value)
          I18n.t("manage.health.checks.#{value}.title", default: value.tr("_", " "))
        end

        def outcome(value)
          said = I18n.t("manage.health.checks.#{@details['check']}.#{value}", default: nil)

          said.is_a?(String) && !said.include?("%{") ? said : value.tr("_", " ")
        end
    end
  end
end
