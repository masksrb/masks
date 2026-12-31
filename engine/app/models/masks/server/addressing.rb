module Masks
  module Server
    module Addressing
      PLACEHOLDER = "{organization}".freeze
      STAND_IN = "organization".freeze
      SHAPE = Regexp.new('\Ahttps?://\{organization\}\.[^/?\#{}]+(?:[/?][^{}\#]*)?\z')
      LABEL = /\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/

      class << self
        def pattern?(value)
          value.to_s.match?(/[{}]/)
        end

        def usable?(value)
          SHAPE.match?(value.to_s)
        end

        def stand_in(value)
          value.to_s.sub("://#{PLACEHOLDER}.", "://#{STAND_IN}.")
        end

        def restore(value)
          value.to_s.sub("://#{STAND_IN}.", "://#{PLACEHOLDER}.")
        end

        def fill(pattern, key)
          pattern.to_s.sub(PLACEHOLDER, key.to_s)
        end

        def above(pattern)
          pattern.to_s.sub("://#{PLACEHOLDER}.", "://")
        end

        def key(pattern, address)
          return nil unless usable?(pattern)

          head, tail = pattern.to_s.split(PLACEHOLDER, 2)
          asked = address.to_s

          return nil if asked.length <= head.length + tail.length
          return nil unless asked.start_with?(head) && asked.end_with?(tail)

          label = asked[head.length...(asked.length - tail.length)]

          label if LABEL.match?(label)
        end

        def organization(patterns, address)
          keys = Array(patterns).filter_map { |pattern| key(pattern, address) }.uniq

          keys.one? ? Organization.active.find_by(key: keys.first) : nil
        end

        def served(address)
          return nil if address.blank? || pattern?(address)

          organization(Client.patterns, address)
        end

        def fronts?(address)
          return false if address.blank? || pattern?(address)

          Client.patterns.any? { |pattern| above(pattern) == address.to_s }
        end

        def reached(held, address)
          return nil if address.blank? || pattern?(address)

          organization(Client.patterns.select { |pattern| Array(held).include?(above(pattern)) }, address)
        end
      end
    end
  end
end
