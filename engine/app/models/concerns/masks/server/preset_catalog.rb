module Masks
  module Server
    module PresetCatalog
      extend ActiveSupport::Concern

      KEY = /\A[a-z0-9][a-z0-9-]*\z/
      URL = %r{\Ahttps?://[^/\s]\S*\z}
      PLACEHOLDER = /\{([a-z_]+)\}/
      SCALARS = [ String, Numeric, true, false ].freeze

      included { attr_reader :definition }

      def initialize(definition)
        @definition = definition
      end

      def key = definition[:key]
      def name = definition[:name]
      def guide = definition[:guide]

      class_methods do
        def all
          definitions.each_value.map { |definition| new(definition) }
        end

        def find(key)
          definition = definitions[key.to_s]

          definition && new(definition)
        end

        private

          def definitions
            sources = [ presets_folder.to_s, registered.dup, Extensions.protocols.dup ]
            return @definitions if @definitions && @sources == sources && !::Rails.env.development?

            @definitions = gather
            @sources = sources
            @definitions
          end

          def gather
            held = built_in.index_by { |definition| definition[:key] }

            (registered.map { |key, given| [ key, given, "the registered preset #{key}" ] } + from_files).each do |key, given, where|
              raise Extensions::Invalid, "#{where} uses the key #{key}, which another preset already has" if held.key?(key)

              held[key] = read(key, given, where)
            end

            held.freeze
          end

          def built_in
            self::ALL
          end

          def presets_folder
            Pathname(::Rails.configuration.masks.presets_path.to_s).join(self::FOLDER)
          end

          def from_files
            return [] unless presets_folder.directory?

            presets_folder.glob("*.{yml,yaml}").sort.map do |path|
              key = path.basename(path.extname).to_s
              raise Extensions::Invalid, "#{path}: the file's name is the preset's key. Use lowercase letters, digits, and dashes." unless key.match?(KEY)

              [ key, YAML.safe_load_file(path, aliases: false), path.to_s ]
            rescue Psych::Exception => e
              raise Extensions::Invalid, "#{path} is not YAML masks can read: #{e.message}"
            end
          end

          def read(key, given, where)
            raise Extensions::Invalid, "#{where} must be a mapping" unless given.is_a?(Hash)

            unknown = given.keys.map(&:to_s) - self::FIELDS.keys.map(&:to_s)
            raise Extensions::Invalid, "#{where} names #{unknown.join(', ')}, which a preset does not have" if unknown.any?

            missing = self::REQUIRED.map(&:to_s).reject { |field| given[field].present? }
            raise Extensions::Invalid, "#{where} needs #{missing.to_sentence}" if missing.any?

            held = self::FIELDS.each_with_object(key: key) do |(field, shape), kept|
              value = given[field.to_s]
              kept[field] = shaped(shape, value, "#{where}: #{field}") unless value.nil?
            end

            check!(held, where)
            held.freeze
          end

          def shaped(shape, value, where)
            case shape
            when :text
              refuse_shape!(where, "text") unless value.is_a?(String)
              value
            when :url
              refuse_shape!(where, "an http or https URL") unless value.is_a?(String) && value.match?(URL)
              value
            when :flag
              refuse_shape!(where, "true or false") unless [ true, false ].include?(value)
              value
            when :list
              refuse_shape!(where, "a list of words") unless value.is_a?(Array) && value.all?(String)
              value
            when :scopes
              refuse_shape!(where, "a list of scopes") unless value.is_a?(String) || (value.is_a?(Array) && value.all?(String))
              Scopes.join(value)
            when :scope_list
              Scopes.list(shaped(:scopes, value, where))
            when :values
              refuse_shape!(where, "a mapping of names to plain values") unless value.is_a?(Hash) && value.values.all? { |one| SCALARS.any? { |kind| kind === one } }
              value.transform_keys(&:to_s)
            when :rows
              shaped(:values, value, where).transform_values(&:to_s).to_a
            end
          end

          def refuse_shape!(where, wanted)
            raise Extensions::Invalid, "#{where} must be #{wanted}"
          end

          def within!(given, allowed, where)
            unknown = Array(given) - allowed
            return if unknown.empty?

            raise Extensions::Invalid, "#{where} names #{unknown.join(', ')}. The choices are #{allowed.join(', ')}."
          end

          def placeholders(*texts)
            texts.flatten.grep(String).flat_map { |text| text.scan(PLACEHOLDER) }.flatten.uniq
          end
      end
    end
  end
end
