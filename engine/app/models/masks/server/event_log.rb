module Masks
  module Server
    module EventLog
      FIELDS = %i[tenant actor client organization].freeze

      module_function

      def write(payload)
        ::Rails.logger.info(line(payload))
      end

      def line(payload)
        fields = FIELDS.filter_map { |field| "#{field}=#{payload[field]}" if payload[field].present? }

        [ "masks:", payload[:action], *fields ].join(" ")
      end
    end
  end
end
