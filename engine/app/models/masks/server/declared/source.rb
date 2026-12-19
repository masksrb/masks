module Masks
  module Server
    class Declared
      class Source
        Missing = Data.define(:where, :name, :variable) do
          def to_s
            "#{where}: #{name.tr('_', ' ')}"
          end
        end

        Line = Data.define(:text, :preview)

        UNFILLED = "unfilled".freeze

        attr_reader :missing, :lines

        class << self
          def configured = new(trusted: true, whole: false)
          def operator = new(trusted: true, whole: true)
          def upload = new(trusted: false, whole: true)
        end

        def initialize(trusted:, whole:)
          @trusted = trusted
          @whole = whole
          @missing = []
          @lines = []
        end

        def trusted? = @trusted
        def whole? = @whole

        def announce(text, preview: text)
          lines << Line.new(text: text, preview: preview)
        end

        def lack(name, where, variable = nil)
          missing << Missing.new(where: where, name: name, variable: variable)
        end

        def secret(variable, name, where, held: false)
          found = ENV[variable.to_s].presence if trusted?

          return found if found
          raise Invalid, "#{variable} holds no #{name.tr('_', ' ')} for #{where}" unless whole?
          return nil if held

          lack(name, where, variable.to_s)
          unfilled(name)
        end

        def resolve(declared, where, held: [])
          given = (declared || {}).to_h.transform_keys(&:to_s)

          given.each_with_object({}) do |(key, value), found|
            name = key.delete_suffix("_env")

            if name == key
              found[key] = value unless value.nil?
            elsif given[name].blank?
              secret(value, name, where, held: held.include?(name))&.then { |read| found[name] = read }
            end
          end
        end

        private

          def unfilled(name)
            return UNFILLED unless name == "private_key"

            OpenSSL::PKey::EC.generate("prime256v1").to_pem
          end
      end
    end
  end
end
