require "ipaddr"

module Masks
  module Server
    module Configuration
      MODES = %i[server engine].freeze
      UNSHARED_CACHE_STORES = %i[memory_store null_store].freeze

      class Settings
        def initialize(credentials)
          @credentials = (credentials || {}).to_h.transform_keys(&:to_sym)
        end

        def [](variable)
          ENV[variable].presence || credential(variable)
        end

        def fetch(variable, default)
          self[variable] || default
        end

        private

          def credential(variable)
            value = @credentials[variable.delete_prefix("MASKS_").downcase.to_sym]

            (value.is_a?(Array) ? value.join(",") : value.to_s).presence
          end
      end

      mattr_accessor :credentials_held

      module_function

      def credentials(app)
        self.credentials_held = app.encrypted(app.config.credentials.content_path, key_path: app.config.credentials.key_path).config[:masks]
      end

      def setting(variable)
        Settings.new(credentials_held)[variable]
      end

      def defaults(credentials: nil)
        setting = Settings.new(credentials)
        config = ActiveSupport::OrderedOptions.new
        config.mode = setting.fetch("MASKS_MODE", "server").to_sym
        config.manage = %w[1 true].include?(setting.fetch("MASKS_MANAGE", "true").downcase)
        config.database = nil
        config.secret = nil
        config.setup_token = setting["MASKS_SETUP_TOKEN"]
        config.recover = setting["MASKS_RECOVER"]
        config.config_path = setting["MASKS_CONFIG"]
        config.themes_path = setting["MASKS_THEMES_PATH"]
        config.presets_path = setting["MASKS_PRESETS_PATH"]
        config.geoip_path = setting["MASKS_GEOIP_PATH"]
        config.docs_url = setting.fetch("MASKS_DOCS_URL", "https://masks.pages.dev")
        config.public_origin_template = setting["MASKS_PUBLIC_ORIGIN_TEMPLATE"]
        config.pin_origin = !::Rails.env.local?
        config.tenant = setting["MASKS_TENANT"]
        config.tenants = setting["MASKS_TENANTS"].to_s.split(/[\s,]+/).reject(&:empty?)
        config.claiming = !%w[0 false].include?(setting.fetch("MASKS_CLAIMING", "true").downcase)
        config.reserved_names = []
        config.dynamic_client_scopes = setting["MASKS_DYNAMIC_CLIENT_SCOPES"]
        config.named_by = setting["MASKS_NAMED_BY"]
        config.dynamic_registration = setting["MASKS_DYNAMIC_REGISTRATION"]
        config.pkce_required = setting["MASKS_PKCE_REQUIRED"]&.then { |value| %w[1 true].include?(value.downcase) }
        config.browsers_only = setting["MASKS_BROWSERS_ONLY"]
        config.blocked_agents = setting["MASKS_BLOCKED_AGENTS"]
        config.mail_from = setting["MASKS_MAIL_FROM"]
        config.smtp_address = setting["MASKS_SMTP_ADDRESS"]
        config.smtp_settings = smtp_settings(config.smtp_address, setting)
        config.host_mailer = false
        config.outbound_allowed = outbound_allowed(setting["MASKS_OUTBOUND_ALLOWED"])
        config.ldap_port = setting.fetch("MASKS_LDAP_PORT", 3389).to_i
        config.on_demand_tls = setting.fetch("MASKS_ON_DEMAND_TLS", "false")
        config.ldap_cert = setting["MASKS_LDAP_CERT"]
        config.ldap_key = setting["MASKS_LDAP_KEY"]
        config.ldap_plaintext = setting.fetch("MASKS_LDAP_PLAINTEXT", "false") == "true"
        config.worker_silence = setting.fetch("MASKS_WORKER_SILENCE", 300).to_i.seconds
        config.queue_wait = setting.fetch("MASKS_QUEUE_WAIT", 600).to_i.seconds
        config.finished_job_retention = setting.fetch("MASKS_FINISHED_JOB_RETENTION", 7 * 24 * 60 * 60).to_i.seconds
        config.failed_job_retention = setting.fetch("MASKS_FAILED_JOB_RETENTION", 30 * 24 * 60 * 60).to_i.seconds
        config.release_check = %w[1 true].include?(setting.fetch("MASKS_RELEASE_CHECK", "false"))
        config.log_events = nil
        config
      end

      def outbound_allowed(value)
        ranges(value, "MASKS_OUTBOUND_ALLOWED", "List the private ranges masks may call, separated by commas.")
      end

      LOOPBACK = [ IPAddr.new("127.0.0.0/8"), IPAddr.new("::1") ].freeze

      def trusted_proxies(value)
        return ActionDispatch::RemoteIp::TRUSTED_PROXIES if value.to_s.strip.empty?
        return LOOPBACK if value.to_s.strip.casecmp?("none")

        LOOPBACK + ranges(value, "MASKS_TRUSTED_PROXIES", "List the proxies in front of masks, separated by commas, or none.")
      end

      def ranges(value, variable, advice)
        value.to_s.split(/[\s,]+/).reject(&:empty?).map do |range|
          IPAddr.new(range)
        rescue IPAddr::InvalidAddressError
          raise "#{variable} holds #{range.inspect}, which is not an address or a range such as 10.20.0.0/16. #{advice}"
        end
      end

      def smtp_settings(address, setting = Settings.new(nil))
        return nil if address.nil?

        port = setting.fetch("MASKS_SMTP_PORT", 587).to_i
        implicit_tls = setting.fetch("MASKS_SMTP_TLS", port == 465 ? "true" : "false") == "true"

        {
          address: address,
          port: port,
          user_name: setting["MASKS_SMTP_USERNAME"],
          password: setting["MASKS_SMTP_PASSWORD"],
          authentication: setting.fetch("MASKS_SMTP_AUTHENTICATION", "plain").to_sym,
          domain: setting["MASKS_SMTP_DOMAIN"],
          tls: implicit_tls,
          enable_starttls: !implicit_tls,
          openssl_verify_mode: OpenSSL::SSL::VERIFY_PEER,
          open_timeout: 10,
          read_timeout: 10
        }.compact
      end

      def unshared_cache_store?(cache_store)
        UNSHARED_CACHE_STORES.include?(Array(cache_store).first&.to_sym)
      end

      def validate!(config, local:, building:, cache_store: nil, action_mailer: nil)
        unless MODES.include?(config.mode)
          raise "masks runs in server or engine mode, and config.masks.mode is #{config.mode.inspect}."
        end

        if action_mailer&.delivery_method.present?
          config.host_mailer = true
          config.mail_from ||= action_mailer.default_options&.dig(:from).presence
        end

        if config.named_by && !%w[nickname email either].include?(config.named_by)
          raise "MASKS_NAMED_BY is #{config.named_by.inspect}, and the only things an " \
                "account can be named by are a nickname, an email address, or either one. " \
                "Set it to nickname, email or either, or leave it unset so each tenant's managers " \
                "choose in /manage."
        end

        manage = setting("MASKS_MANAGE")
        if manage && !%w[true false 1 0].include?(manage.downcase)
          raise "MASKS_MANAGE is #{manage.inspect}. Set it to false to serve no /manage and no manage " \
                "API, and run each tenant from a declared file or db/seeds.rb, or leave it unset to serve them."
        end

        pkce_required = setting("MASKS_PKCE_REQUIRED")
        if pkce_required && !%w[true false 1 0].include?(pkce_required.downcase)
          raise "MASKS_PKCE_REQUIRED is #{pkce_required.inspect}. Set it to true or false, or leave it unset " \
                "to let each tenant's managers choose."
        end

        if config.dynamic_registration && !%w[off anything bounded].include?(config.dynamic_registration)
          raise "MASKS_DYNAMIC_REGISTRATION is #{config.dynamic_registration.inspect}. " \
                "Dynamic registration is off, on for anything a manager does not have to grant, " \
                "or on and bounded by MASKS_DYNAMIC_CLIENT_SCOPES. Set it to off, anything or " \
                "bounded, or leave it unset so each tenant's managers choose in /manage."
        end

        unless [ true, false, "true", "false" ].include?(config.on_demand_tls)
          raise "MASKS_ON_DEMAND_TLS is #{config.on_demand_tls.inspect}. Set it to true to answer a " \
                "proxy's certificate check at /tls/allowed, or to false, or leave it unset, to keep " \
                "that path closed."
        end

        Locations.check!(config.geoip_path) unless building

        if config.presets_path && !building && !File.directory?(config.presets_path)
          raise "MASKS_PRESETS_PATH names #{config.presets_path}, which is not a folder. Point it at a folder " \
                "that holds a providers folder, an apps folder, or both, or leave it unset."
        end

        return if local || building

        if config.mail_from && config.smtp_address.nil? && !config.host_mailer
          raise "MASKS_MAIL_FROM is set but MASKS_SMTP_ADDRESS is not. Mail would be handed to a " \
                "local sendmail that is not there, and every invitation and password reset would " \
                "be dropped without an error anyone sees. Set MASKS_SMTP_ADDRESS, or " \
                "config.action_mailer.delivery_method in the app masks runs in."
        end

        if config.setup_token && config.setup_token.length < 24
          raise "MASKS_SETUP_TOKEN is #{config.setup_token.length} characters, and at least 24 are " \
                "required outside development. Whoever holds it creates the first account of every " \
                "tenant that has none, and that account manages the tenant."
        end

        if !config.manage && config.public_origin_template.nil? && config.pin_origin
          raise "masks serves no /manage, so no setup screen will keep the address it answers at. Set " \
                "MASKS_PUBLIC_ORIGIN_TEMPLATE, or config.masks.public_origin_template, to that address."
        end

        if config.mode == :engine && config.database.nil?
          raise "masks in engine mode needs a database of its own. Set config.masks.database to " \
                "the name of a database.yml entry whose role cannot bypass row-level security."
        end

        if unshared_cache_store?(cache_store)
          raise "config.cache_store is #{Array(cache_store).first.inspect}, which every process keeps " \
                "to itself. masks holds one-time sign-in state, rate limits, and health findings in " \
                "Rails.cache, so a provider's callback redeemed in one process is lost in the next. " \
                "Use a store every process shares, such as :solid_cache_store, :redis_cache_store " \
                "or :mem_cache_store."
        end
      end
    end
  end
end
