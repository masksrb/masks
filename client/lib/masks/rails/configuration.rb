module Masks
  module Rails
    class Configuration
      class Unconfigured < Masks::Client::Error
        def initialize(description)
          super("not_configured", description)
        end
      end

      Privilege = Struct.new(:name, :scopes, :roles, :organization, keyword_init: true)
      PRIVILEGE_KEYS = %w[scope role organization].freeze
      OFFLINE_CLIENT = "offline".freeze

      FRONT_DOOR_SCOPE = %w[openid profile email memberships].freeze

      attr_reader :privileges, :fake
      attr_accessor :scope, :namespace, :resource, :resource_scopes, :after_sign_in,
                    :after_sign_out, :parent_controller, :delegates, :offline, :own_scope
      attr_writer :issuer, :redirect_uri, :name, :credentials, :store, :forget, :logged_out,
                  :signed_in, :delegation_redirect_uri, :organization, :organization_addresses, :front_door, :manages, :cache, :replay

      def initialize
        @scope = Masks::Client::Session::DEFAULT_SCOPE
        @privileges = {}
        @resource_scopes = []
        @after_sign_in = "/"
        @after_sign_out = "/"
        @parent_controller = "ActionController::Base"
        @delegates = false
        @own_scope = []
        @offline = %w[1 true].include?(ENV["MASKS_OFFLINE"].to_s.downcase)
      end

      def offline!(env = ::Rails.env)
        unless env.development? || env.test?
          raise Unconfigured, "offline mode signs anyone in as whoever they say they are, so it runs in " \
                              "development and test only, and this is #{env}"
        end

        return @fake if @fake

        require "masks/client/fake"

        @fake = Masks::Client::Fake.start(scope: Array(@scope).join(" "))
        @fake.add(OFFLINE_CLIENT, secret: OFFLINE_CLIENT)
        @issuer = @fake.url
        @credentials = { "client_id" => OFFLINE_CLIENT, "client_secret" => OFFLINE_CLIENT }
        @fake
      end

      def offline?
        !@fake.nil?
      end

      def default_credentials
        @default_credentials ||= Credentials.new(::Rails.root.join("config", "masks.json"))
      end

      def name_for(request)
        resolve(@name, request).presence || ::Rails.application.class.module_parent_name
      end

      def issuer_for(request)
        resolve(@issuer, request) ||
          raise(Unconfigured, "Masks::Rails.config.issuer is not set")
      end

      def redirect_uri_for(request)
        resolve(@redirect_uri, request) ||
          "#{request.base_url}#{routes.callback_path}"
      end

      def delegation_redirect_uri_for(request)
        return nil unless delegates

        resolve(@delegation_redirect_uri, request)
      end

      def resource_for(request)
        resolve(@resource, request) unless front_door?(request)
      end

      def front_door_for(request)
        resolve(@front_door, request).to_s.chomp("/").presence
      end

      def front_door?(request)
        held = front_door_for(request)

        held.present? && URI.parse(held).host.to_s.casecmp?(request.host.to_s)
      rescue URI::InvalidURIError
        false
      end

      def scope_at(request)
        front_door?(request) ? FRONT_DOOR_SCOPE : scope
      end

      def organization_for(request)
        resolve(@organization, request)
      end

      def credentials_for(request)
        held = @credentials ? resolve(@credentials, request) : default_credentials.read
        held ||= {}

        held.respond_to?(:to_h) ? held.to_h.transform_keys(&:to_s) : {}
      end

      def client_id_for(request)
        credentials_for(request)["client_id"].presence
      end

      def client_secret_for(request)
        credentials_for(request)["client_secret"].presence
      end

      def configured?(request)
        client_id_for(request).present?
      end

      def backchannel_logout_uri_for(request)
        "#{request.base_url}#{routes.backchannel_logout_path}"
      end

      def logged_out!(request, logout)
        hear(@logged_out, request, logout)
      end

      def signed_in!(request, masked)
        hear(@signed_in, request, masked)
      end

      def manages?(request, masked = nil)
        case @manages
        when Symbol, String then masked&.privilege?(@manages) || false
        when nil then false
        else @manages.call(*[ request, masked ].first(@manages.arity.abs.clamp(1, 2))) ? true : false
        end
      end

      def can_forget?
        @forget.respond_to?(:call) || !@store.respond_to?(:call)
      end

      def forget!(request)
        return @forget.call(request) if @forget.respond_to?(:call)
        raise Unconfigured, "Masks::Rails.config.forget is not set" if @store.respond_to?(:call)

        default_credentials.clear!
      end

      def store!(request, registration)
        return default_credentials.write(registration) unless @store.respond_to?(:call)

        @store.call(request, registration)
      end

      def session_for(request)
        raise Unconfigured, "this app has not shaken hands with #{issuer_for(request)}" unless configured?(request)

        Masks::Client::Session.new(
          issuer: issuer_for(request),
          client_id: client_id_for(request),
          client_secret: client_secret_for(request),
          redirect_uri: redirect_uri_for(request),
          scope: scope_at(request)
        )
      end

      def resource_server_for(request)
        url = Array(resource_for(request)).first

        raise Unconfigured, "Masks::Rails.config.resource is not set" if url.nil?

        Masks::Client::Resource.new(
          issuer: issuer_for(request),
          url: url,
          scopes: resource_scopes,
          replay: @replay || Cache.new(cache)
        )
      end

      def cache
        return @cache if @cache

        held = ::Rails.cache if ::Rails.respond_to?(:cache)

        return held unless held.nil? || held.is_a?(ActiveSupport::Cache::NullStore)

        @process_cache ||= ActiveSupport::Cache::MemoryStore.new
      end

      def handshake_for(request)
        resource = Array(resolve(@resource, request)).first ||
          raise(Unconfigured, "Masks::Rails.config.resource is not set")
        front = front_door_for(request)

        Masks::Client::Handshake.new(
          issuer_for(request),
          name: name_for(request),
          resource: every_organization(resource, request),
          redirect_uris: ([ redirect_uri_for(request), delegation_redirect_uri_for(request) ].compact.uniq
            .map { |uri| every_organization(uri, request) } + [ ("#{front}#{routes.callback_path}" if front) ]).compact.uniq,
          return_to: return_to_for(request),
          scope: front ? (approved_scope | FRONT_DOOR_SCOPE) : approved_scope,
          backchannel_logout_uri: every_organization(backchannel_logout_uri_for(request), request),
          post_logout_redirect_uri: every_organization(post_logout_redirect_uri_for(request), request)
        )
      end

      def every_organization(address, request)
        return address if address.nil? || !resolve(@organization_addresses, request)
        return address.to_s.sub(%r{\A(https?://)}, '\1{organization}.') if front_door?(request)

        key = organization_for(request).to_s

        return address if key.empty?

        address.to_s.sub(%r{\A(https?://)#{Regexp.escape(key)}\.}, '\1{organization}.')
      end

      def privileges=(value)
        @privileges = value.to_h.to_h do |name, spec|
          held = spec.is_a?(Hash) ? spec.transform_keys(&:to_s) : { "scope" => spec }
          unknown = held.keys - PRIVILEGE_KEYS

          raise ArgumentError, "the #{name} privilege names #{unknown.join(', ')}, which is not #{PRIVILEGE_KEYS.join(', ')}" if unknown.any?

          [ name.to_s, Privilege.new(name: name.to_s, scopes: Array(held["scope"]).map(&:to_s),
                                     roles: Array(held["role"]).map(&:to_s), organization: held["organization"]&.to_s) ]
        end
      end

      def privilege(name)
        privileges.fetch(name.to_s) { raise ArgumentError, "Masks::Rails.config.privileges has no #{name}" }
      end

      def scope_for(requested)
        wanted = (requested.to_s.split & privileges.keys).flat_map { |name| privileges[name].scopes }
        wanted.empty? ? nil : (Array(scope) + wanted).uniq
      end

      def approved_scope
        delegated = delegates ? [ Masks::Client::Delegations::SCOPE ] : []

        asked = (Array(scope) + privileges.values.flat_map(&:scopes) + Array(own_scope)).uniq
        return asked + delegated if namespace.blank?

        outside = asked.reject { |name| name.to_s.start_with?(namespace) }

        outside + [ namespace ] + delegated
      end

      def return_to_for(request)
        "#{origin_for(request)}#{routes.handshake_callback_path}"
      end

      def post_logout_redirect_uri_for(request)
        "#{origin_for(request)}#{routes.logout_return_path}"
      end

      private

        def origin_for(request)
          uri = URI.parse(redirect_uri_for(request))
          port = ":#{uri.port}" unless uri.port == uri.default_port

          "#{uri.scheme}://#{uri.host}#{port}"
        end

        def routes
          Masks::Rails::Engine.routes.url_helpers
        end

        def hear(hook, request, about)
          return unless hook.respond_to?(:call)

          hook.arity == 1 ? hook.call(about) : hook.call(request, about)
        end

        def resolve(value, request)
          return value unless value.respond_to?(:call)

          value.arity.zero? ? value.call : value.call(request)
        end
    end

    class << self
      def config
        @config ||= Configuration.new
      end

      def configure
        yield config
        config
      end
    end
  end
end
