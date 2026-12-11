module Masks
  module Routes
    ACTOR = "masks.actor".freeze
    TOKEN = "masks.token".freeze
    WITH = %i[session token].freeze

    Rule = Data.define(:patterns, :with, :scope) do
      def self.build(patterns, with:, scope:)
        raise ArgumentError, "mask needs at least one path" if patterns.empty?
        raise ArgumentError, "mask with: must be one of #{WITH.join(', ')}" unless WITH.include?(with)
        raise ArgumentError, "mask scope: goes with with: :token" if scope.present? && with != :token

        new(patterns: patterns.map { |pattern| compile(pattern) }, with: with, scope: Server::Scopes.list(scope))
      end

      def self.compile(pattern)
        path = pattern.to_s.chomp("/")
        raise ArgumentError, "a mask path starts with /, not #{pattern.inspect}" unless path.start_with?("/")

        segments = path.split("/", -1).drop(1).map { |segment| segment == "*" ? "[^/]+" : Regexp.escape(segment) }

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

    class Middleware
      def initialize(app)
        @app = app
      end

      def call(env)
        request = ActionDispatch::Request.new(env)
        rule = rule_for(request)

        return @app.call(env) if rule.nil?

        admitted = rule.with == :token ? admit_token(request, rule) : admit_session(request)

        admitted || @app.call(env)
      end

      private

        def routes
          ::Rails.application.routes
        end

        def rule_for(request)
          path = request.path_info
          return nil if request.path_parameters.empty? && Server::WellKnown.mount_paths(routes).any? { |mount| path.start_with?("#{mount}/") || path == mount }

          routes.masks.find { |rule| rule.matches?(path) }
        end

        def admit_session(request)
          actor = Server.actor_for(request)

          if actor
            request.env[ACTOR] = actor
            return nil
          end

          return [ 401, { "content-type" => "text/plain" }, [ "Sign in first." ] ] unless page_request?(request)

          login = login_url(request)
          return [ 401, { "content-type" => "text/plain" }, [ "Sign in first." ] ] if login.nil?

          [ 302, { "location" => login, "content-type" => "text/plain" }, [ "" ] ]
        end

        def page_request?(request)
          request.get? && !request.xhr? && request.formats.any? { |format| format.html? || format.to_s == "*/*" }
        end

        def admit_token(request, rule)
          tenant = Server::Tenant.resolve(request.host)
          token = tenant && presented_token(request, tenant)

          return refuse_token(request, tenant, "invalid_token") if token.nil?

          Server::Tenancy.switch(tenant) do
            return refuse_token(request, tenant, "insufficient_scope", status: 403) unless Server::Scopes.covers?(token.scopes, rule.scope)

            request.env[TOKEN] = token
            request.env[ACTOR] = token.actor
          end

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

            token
          end
        rescue JWT::DecodeError
          nil
        end

        def refuse_token(request, tenant, error, status: 401)
          realm = issuer_origin(request) || request.base_url
          challenge = %(Bearer realm="#{realm}", error="#{error}")

          [ status, { "content-type" => "text/plain", "www-authenticate" => challenge }, [ error.tr("_", " ").capitalize + "." ] ]
        end

        def mount_for(request)
          Server::WellKnown.mounts(routes).find do |_path, route|
            route.app.respond_to?(:matches?) ? route.app.matches?(request) : true
          end&.first
        end

        def issuer_origin(request)
          mount = mount_for(request)

          mount && "#{request.base_url}#{mount}"
        end

        def login_url(request)
          mount = mount_for(request)
          return nil if mount.nil?

          "#{request.base_url}#{mount}/login?#{Rack::Utils.build_query(return_to: request.fullpath)}"
        end
    end
  end
end
