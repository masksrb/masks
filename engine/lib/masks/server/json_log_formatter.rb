module Masks
  module Server
    class JsonLogFormatter < ::Logger::Formatter
      include ActiveSupport::TaggedLogging::Formatter

      def call(severity, time, _progname, message)
        line = { time: time.utc.iso8601(3), level: severity, message: msg2str(message).strip }
        tags = current_tags

        line[:tags] = tags if tags.any?

        "#{line.to_json}\n"
      end
    end
  end
end
