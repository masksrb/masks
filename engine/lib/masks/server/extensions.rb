module Masks
  module Server
    module Extensions
      class Invalid < StandardError; end

      LoginStep = Data.define(:class_name, :before, :after)
      Protocol = Data.define(:key, :class_name, :name)

      KEY = /\A[a-z0-9][a-z0-9-]*\z/
      DEFAULT_STEP_POSITION = "consent".freeze

      class << self
        def clear!
          @senders = @protocols = @login_steps = @provider_presets = @app_presets = nil
        end

        def senders = @senders ||= []
        def protocols = @protocols ||= {}
        def login_steps = @login_steps ||= {}
        def provider_presets = @provider_presets ||= {}
        def app_presets = @app_presets ||= {}

        def any?
          [ senders, protocols, login_steps, provider_presets, app_presets ].any?(&:any?)
        end

        def add_sender(sender)
          senders << class_name(sender) unless senders.include?(class_name(sender))
        end

        def add_protocol(key, federation, name: nil)
          key = key!(key, "a provider protocol")

          protocols[key] = Protocol.new(key: key, class_name: class_name(federation), name: name.presence&.to_s || key.titleize)
        end

        def add_login_step(step, before: nil, after: nil)
          raise Invalid, "#{step} goes before one login step or after one, and it names both" if before && after

          before ||= DEFAULT_STEP_POSITION if after.nil?
          login_steps[class_name(step)] = LoginStep.new(class_name: class_name(step), before: before&.to_s, after: after&.to_s)
        end

        def add_provider_preset(key, definition)
          provider_presets[key!(key, "a provider preset")] = definition.deep_stringify_keys
        end

        def add_app_preset(key, definition)
          app_presets[key!(key, "an app preset")] = definition.deep_stringify_keys
        end

        def resolve(name, *bases)
          found = name.safe_constantize || raise(Invalid, "masks was told to use #{name}, and there is no class by that name")

          unless found.is_a?(Class) && bases.any? { |base| found < base }
            raise Invalid, "#{name} must inherit from #{bases.map(&:name).to_sentence(last_word_connector: ', or ', two_words_connector: ' or ')}"
          end

          found
        end

        def validate!
          Sender.services
          Provider.protocols.each { |key| Provider.federation_for(key) }
          Login.states
          ProviderPreset.all
          AppPreset.all
        end

        private

          def class_name(given)
            (given.is_a?(Class) ? given.name : given).to_s.delete_prefix("::").presence ||
              raise(Invalid, "masks registers a class by name, and that one has none")
          end

          def key!(key, what)
            key.to_s.match?(KEY) ? key.to_s : raise(Invalid, "#{key.inspect} cannot key #{what}. Use lowercase letters, digits, and dashes.")
          end
      end
    end
  end

  class << self
    def register_sender(sender)
      Server::Extensions.add_sender(sender)
    end

    def register_protocol(key, federation, name: nil)
      Server::Extensions.add_protocol(key, federation, name: name)
    end

    def register_login_step(step, before: nil, after: nil)
      Server::Extensions.add_login_step(step, before: before, after: after)
    end

    def register_provider_preset(key, **definition)
      Server::Extensions.add_provider_preset(key, definition)
    end

    def register_app_preset(key, **definition)
      Server::Extensions.add_app_preset(key, definition)
    end
  end
end
