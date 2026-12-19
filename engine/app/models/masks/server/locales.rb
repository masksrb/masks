module Masks
  module Server
    module Locales
      LONGEST = 512
      TAG = /\A[a-z]{1,8}(?:-[a-z0-9]{1,8})*\z/
      WORDING = %w[logins.page logins.identify logins.shared].freeze
      QUALITY = /\Aq=(\d(?:\.\d{1,3})?)\z/i

      class << self
        def available
          I18n.available_locales.select { |locale| worded?(locale) }
        end

        def negotiate(header, asked: nil)
          chosen(asked.to_s.split) || chosen(requested(header)) || chosen([ tag(I18n.default_locale) ]) || :en
        end

        def tag(locale = I18n.locale)
          locale.to_s.tr("_", "-")
        end

        private

          def chosen(tags)
            tags.first(10).lazy.filter_map { |tag| tag.to_s.downcase.match?(TAG) && match(tag.to_s.downcase) }.first
          end

          def requested(header)
            header.to_s[0, LONGEST].split(",").filter_map { |entry| weighed(entry) }
                  .sort_by { |_, weight| -weight }
                  .map(&:first)
          end

          def weighed(entry)
            tag, *parameters = entry.split(";").map { |part| part.strip.downcase }
            return nil unless tag&.match?(TAG)

            given = parameters.filter_map { |parameter| parameter[QUALITY, 1] }.first
            weight = given ? Float(given, exception: false) : 1.0
            return nil if weight.nil? || weight <= 0

            [ tag, weight ]
          end

          def match(tag)
            language = tag.split("-").first
            spoken = I18n.available_locales.select { |locale| tag(locale).downcase.split("-").first == language && worded?(locale) }

            spoken.find { |locale| tag(locale).downcase == tag } || spoken.find { |locale| tag(locale).downcase == language } || spoken.first
          end

          def worded?(locale)
            WORDING.any? { |key| I18n.exists?(key, locale, fallback: false) }
          end
      end
    end
  end
end
