module Masks
  module Routes
    ACTOR = "masks.actor".freeze
    TOKEN = "masks.token".freeze
    WITH = %i[session token].freeze
    ASSETS = %w[/masks-assets /masks-public].freeze

    Rule = Data.define(:patterns, :with, :scope) do
      def self.build(patterns, with:, scope:)
        raise ArgumentError, "mask needs at least one path" if patterns.empty?
        raise ArgumentError, "mask with: must be one of #{WITH.join(', ')}" unless WITH.include?(with)

        new(patterns: patterns.map { |pattern| compile(pattern) }, with: with, scope: Server::Scopes.list(scope))
      end

      def self.compile(pattern)
        path = pattern.to_s
        raise ArgumentError, "a mask path starts with /, not #{pattern.inspect}" unless path.start_with?("/")

        return %r{\A/} if path.delete("/").empty?

        segments = path.chomp("/").split("/", -1).drop(1).map { |segment| segment == "*" ? "[^/]+" : Regexp.escape(segment) }

        %r{\A/#{segments.join('/')}(?:/|\z)}
      end

      def matches?(path)
        patterns.any? { |pattern| pattern.match?(path) }
      end
    end

    module Mapper
      def mask(*paths, with: :session, scope: nil)
        @set.masks << Rule.build(paths.flatten, with: with, scope: scope)
      end
    end

    module Set
      def masks
        @masks ||= []
      end

      def clear!
        @masks = []
        super
      end
    end

    class << self
      def mounts_for(request)
        request.env["masks.mounts"] ||= Server::WellKnown.remembered(::Rails.application.routes.tap(&:routes)).select do |_path, route|
          route.app.respond_to?(:matches?) ? route.app.matches?(request) : true
        end
      end

      def mount_for(request)
        mounts_for(request).first&.first
      end

      def app_origin(request)
        "#{request.base_url}#{request.script_name}"
      end

      def issuer_origin(request)
        mount = mount_for(request)

        mount && "#{app_origin(request)}#{mount}"
      end
    end

    class Middleware
      def initialize(app)
        @app = app
      end

      def call(env)
        request = ActionDispatch::Request.new(env)
        rule = rule_for(request)

        return @app.call(env) if rule.nil?

        refused = ::Rails.application.executor.wrap do
          rule.with == :token ? admit_token(request, rule) : admit_session(request, rule)
        end

        refused || @app.call(env)
      end

      private

        def routes
          ::Rails.application.routes.tap(&:routes)
        end

        def rule_for(request)
          path = canonical(request.path_info)

          return nil if ASSETS.any? { |prefix| under?(path, prefix) }
          return nil if mounts_for(request).any? { |mount, _route| under?(path, mount) }

          routes.masks.find { |rule| rule.matches?(path) }
        end

        def canonical(path_info)
          path = Rack::Utils.unescape_path(path_info)
          return path_info unless Rack::Utils.valid_path?(path)

          Rack::Utils.clean_path_info(path)
        end

        def under?(path, prefix)
          path == prefix || path.start_with?("#{prefix}/")
        end

        def mounts_for(request)
          Routes.mounts_for(request)
        end

        def admit_session(request, rule)
          actor = request.env[ACTOR] || Server.actor_for(request)

          if actor
            request.env[ACTOR] = actor
            return admit_actor(request, rule)
          end

          return [ 401, { "content-type" => "text/plain" }, [ "Sign in first." ] ] unless page_request?(request)

          login = login_url(request)
          return [ 401, { "content-type" => "text/plain" }, [ "Sign in first." ] ] if login.nil?

          [ 302, { "location" => login, "content-type" => "text/plain" }, [ "" ] ]
        end

        def page_request?(request)
          return false unless request.get? && !request.xhr?

          accept = request.headers["Accept"].to_s
          accept.blank? || accept.include?("text/html") || accept.include?("*/*")
        end

        def admit_token(request, rule)
          return admit_actor(request, rule) if request.env[ACTOR]

          tenant = Server::Tenant.resolve(request.host)
          token = tenant && presented_token(request, tenant)

          return refuse_token(request, "invalid_token") if token.nil?

          Server::Tenancy.switch(tenant) do
            return refuse_token(request, "insufficient_scope", status: 403) unless Server::Scopes.covers?(token.scopes, rule.scope)

            request.env[TOKEN] = token
            request.env[ACTOR] = token.actor
          end

          nil
        end

        def admit_actor(request, rule)
          actor = request.env[ACTOR]

          return refuse_token(request, "insufficient_scope", status: 403) unless rule.scope.all? { |scope| actor.holds?(scope) }

          nil
        end

        def presented_token(request, tenant)
          scheme, secret = request.authorization.to_s.split(" ", 2)
          return nil unless scheme.to_s.casecmp?("Bearer") && secret.present?

          origin = issuer_origin(request)
          return nil if origin.nil?

          Server::Tenancy.switch(tenant) do
            claims = Server::AccessToken.decode(secret.strip, issuer: Server::Issuer.new(tenant, origin))
            token = Server::AccessToken.live.includes(:actor, :client).find_by(digest: claims["jti"])

            next nil if token.nil? || token.bound?
            next nil if token.actor&.suspended?
            next nil unless for_this_app?(token, request)

            token
          end
        rescue JWT::DecodeError
          nil
        end

        def for_this_app?(token, request)
          audience = Array(token.audience)
          here = app_origin(request)

          audience.empty? || audience.any? { |resource| under?(resource, here) }
        end

        def refuse_token(request, error, status: 401)
          realm = issuer_origin(request) || app_origin(request)
          challenge = %(Bearer realm="#{realm}", error="#{error}")

          [ status, { "content-type" => "text/plain", "www-authenticate" => challenge }, [ error.tr("_", " ").capitalize + "." ] ]
        end

        def app_origin(request)
          Routes.app_origin(request)
        end

        def mount_for(request)
          Routes.mount_for(request)
        end

        def issuer_origin(request)
          Routes.issuer_origin(request)
        end

        def login_url(request)
          mount = mount_for(request)
          return nil if mount.nil?

          "#{app_origin(request)}#{mount}/login?#{Rack::Utils.build_query(return_to: request.fullpath)}"
        end
    end
  end
end
