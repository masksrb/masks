module Masks
  module Server
    module EventLog
      FIELDS = %i[tenant actor client organization].freeze

      module_function

      def call(event)
        ::Rails.logger.info(line(event.payload))
      end

      def silenced?(_name)
        !Server.config.log_events
      end

      def line(payload)
        fields = FIELDS.filter_map { |field| "#{field}=#{payload[field]}" if payload[field].present? }

        [ "masks:", payload[:action], *fields ].join(" ")
      end
    end
  end
end
