require "rails-i18n"
require "argon2id"
require "bcrypt"
require "jwt"
require "ruby-saml"
require "rack/oauth2"
require "openid_connect"
require "rqrcode"
require "rotp"
require "webauthn"
require "fido_metadata"
require "device_detector"
require "graphql"
require "premailer/rails"
require "vite_rails"

module Masks
  PROTOCOL_VERSION = 1

  def self.seed(&block)
    Server::Seeds.apply!(&block).each { |line| puts "masks: #{line}" }
  end

  def self.import(tenant: nil, &block)
    Server::Import.apply!(tenant: tenant, &block).tap { |import| puts "masks: #{import.summary}" }
  end

  def self.on(action = nil, &block)
    pattern = action ? "#{action}#{Server::NOTIFIED}" : Server::NOTIFIED_PATTERN

    ActiveSupport::Notifications.subscribe(pattern) { |event| block.call(event.payload[:record]) }
  end

  def self.to_bool(val, default: false)
    return default if val.nil?

    ActiveModel::Type::Boolean.new.cast(val)
  end

  module Server
    NOTIFIED = ".masks".freeze
    NOTIFIED_PATTERN = /\.masks\z/
    LDAP_DATABASE_SLOTS = 2
    JOB_DATABASE_SLOTS = 6

    class << self
      def pool_size(threads = ENV.fetch("RAILS_MAX_THREADS", 3))
        Integer(threads) + LDAP_DATABASE_SLOTS + JOB_DATABASE_SLOTS
      end

      DATABASES = %w[postgres sqlite mysql].freeze

      def database
        held = ENV.fetch("MASKS_DATABASE", "postgres")

        raise ArgumentError, "MASKS_DATABASE is #{held}. Set it to postgres, sqlite, or mysql." unless DATABASES.include?(held)

        held
      end

      def sqlite?
        database == "sqlite"
      end

      def mysql?
        database == "mysql"
      end

      def table_name_prefix
        ""
      end

      def config
        ::Rails.application.config.masks
      end

      def engine?
        config.mode == :engine
      end

      def secret_key_base
        return ::Rails.application.secret_key_base unless engine?

        config.secret.presence ||
          ::Rails.application.key_generator.generate_key("masks/server secret_key_base", 64).unpack1("H*")
      end

      def key_generator
        return ::Rails.application.key_generator unless engine?

        @key_generator ||= ActiveSupport::CachingKeyGenerator.new(
          ActiveSupport::KeyGenerator.new(secret_key_base, iterations: 1000)
        )
      end

      def message_verifier(purpose)
        return ::Rails.application.message_verifier(purpose) unless engine?

        ActiveSupport::MessageVerifier.new(key_generator.generate_key("masks/server #{purpose}"))
      end

      def actor_for(request)
        session_for(request)&.actor
      end

      def session_for(request)
        tenant = Tenant.resolve(request.host)
        return nil if tenant.nil?

        secret = cookies_for(request).encrypted[:masks_session]
        return nil if secret.blank?

        Tenancy.switch(tenant) { Session.resume(secret, bound: false)&.tap(&:actor) }
      end

      def cookies_for(request)
        env = request.env.except("action_dispatch.cookies").merge(
          "action_dispatch.key_generator" => key_generator,
          "action_dispatch.secret_key_base" => secret_key_base,
          "action_dispatch.cookies_rotations" => ActiveSupport::Messages::RotationConfiguration.new
        )

        ActionDispatch::Request.new(env).cookie_jar
      end

      def vite_options
        {
          root: Engine.root, public_dir: "public", public_output_dir: "masks-assets",
          mode: "production", auto_build: false, skip_proxy: true
        }
      end

      def vite_ruby
        @vite_ruby ||= ViteRuby.new(**vite_options)
      end

      def key_provider
        @key_provider ||= TenantKeyProvider.new(shared_key_provider)
      end

      def tenant_key_provider
        @tenant_key_provider ||= TenantKeyProvider.new(shared_key_provider, keyed: true)
      end

      def shared_key_provider
        return nil unless engine?

        @shared_key_provider ||= ActiveRecord::Encryption::KeyProvider.new(
          ActiveRecord::Encryption::Key.new(key_generator.generate_key("masks/server encryption", 32))
        )
      end
    end
  end
end

require_relative "server/version"
require_relative "server/configuration"
require_relative "server/extensions"
require_relative "server/recurring"
require_relative "server/database_grants"
require_relative "server/browser_access"
require_relative "server/isolation"
require_relative "server/ml_dsa"
require_relative "server/ml_dsa_cose"
require_relative "server/tenant_key_provider"
require_relative "server/locations"
require_relative "server/forwarding"
require_relative "server/forwarded_app"
require_relative "controller"
require_relative "routes"
require_relative "testing"
require_relative "server/well_known"
require_relative "server/log_tags"
require_relative "server/json_log_formatter"
require_relative "server/dialect"
require_relative "server/migrated_schema"
require_relative "server/sqlite"
require_relative "server/mysql"
require_relative "server/tenancy"
require_relative "server/tenancy/migration"
require_relative "server/tenancy/job"
require_relative "job"
require_relative "server/tenancy/middleware"
require_relative "server/request_metrics"
require_relative "server/event_log"
require_relative "server/engine"
