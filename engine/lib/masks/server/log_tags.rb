module Masks
  module Server
    module LogTags
      module_function

      def with(*tags)
        logger = ::Rails.logger

        return yield unless logger.respond_to?(:push_tags)

        logger.push_tags(*tags)

        begin
          yield
        ensure
          logger.pop_tags(tags.size)
        end
      end
    end
  end
end
