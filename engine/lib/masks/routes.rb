module Masks
  module Routes
    ACTOR = "masks.actor".freeze
    TOKEN = "masks.token".freeze
    WITH = %i[session token].freeze
    ASSETS = %w[/masks-assets /masks-public].freeze
    SIGN_IN_FIRST = "Sign in first.".freeze
    UNCLEAR_PATH = "This path can be read as two addresses. Remove the .. from it.".freeze

    class Ambiguous < StandardError; end

    Pattern = Data.define(:regexp, :depth) do
      def self.compile(pattern)
        path = pattern.to_s
        raise ArgumentError, "a mask path starts with /, not #{pattern.inspect}" unless path.start_with?("/")

        return new(regexp: %r{\A/}, depth: [ 0, 0 ]) if path.delete("/").empty?

        segments = path.chomp("/").split("/", -1).drop(1)
        matchers = segments.map { |segment| segment == "*" ? "[^/]+" : Regexp.escape(segment) }

        new(regexp: %r{\A/#{matchers.join('/')}(?:[/.]|\z)}, depth: [ segments.size, segments.count { |segment| segment != "*" } ])
      end

      def match?(path)
        regexp.match?(path)
      end
    end

    Rule = Data.define(:patterns, :with, :scope) do
      def self.build(patterns, with:, scope:)
        raise ArgumentError, "mask needs at least one path" if patterns.empty?
        raise ArgumentError, "mask with: must be one of #{WITH.join(', ')}" unless WITH.include?(with)

        new(patterns: patterns.map { |pattern| Pattern.compile(pattern) }, with: with, scope: Server::Scopes.list(scope))
      end

      def self.across(stacks)
        return nil if stacks.empty?
        raise Ambiguous if stacks.map(&:with).uniq.many?

        new(patterns: stacks.first.patterns, with: stacks.first.with, scope: stacks.flat_map(&:scope).uniq)
      end

      def self.stack(rules, path)
        matching = rules.select { |rule| rule.matches?(path) }
        return nil if matching.empty?

        deepest = matching.map { |rule| rule.depth(path) }.max
        decisive = matching.find { |rule| rule.depth(path) == deepest }

        new(patterns: decisive.patterns, with: decisive.with, scope: matching.flat_map(&:scope).uniq)
      end

      def matches?(path)
        patterns.any? { |pattern| pattern.match?(path) }
      end

      def depth(path)
        patterns.select { |pattern| pattern.match?(path) }.map(&:depth).max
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

      def page_request?(request)
        return false unless request.get? && !request.xhr?

        accept = request.headers["Accept"].to_s
        accept.blank? || accept.include?("text/html") || accept.include?("*/*")
      end

      def sign_in_here?(request)
        return true if mount_for(request)

        ::Rails.logger&.warn("masks is not mounted at #{request.host}, so nobody can sign in to #{request.path} there. " \
                             "To sign this app in against masks at another hostname, use Masks::Rails from the masks-client gem.")
        false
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
        begin
          rule = rule_for(request)
        rescue Ambiguous
          return [ 400, { "content-type" => "text/plain" }, [ UNCLEAR_PATH ] ]
        end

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
          Rule.across(readings(request.path_info).filter_map do |path|
            Rule.stack(routes.masks, path) unless open?(request, path)
          end)
        end

        def open?(request, path)
          ASSETS.any? { |prefix| under?(path, prefix) } || mounts_for(request).any? { |mount, _route| under?(path, mount) }
        end

        def readings(path_info)
          routed = ActionDispatch::Journey::Router::Utils.normalize_path(path_info)
          unescaped = Rack::Utils.unescape_path(path_info)
          return [ routed ] unless Rack::Utils.valid_path?(unescaped)

          [ routed, unescaped.squeeze("/"), Rack::Utils.clean_path_info(unescaped) ].uniq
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

          return [ 401, { "content-type" => "text/plain" }, [ SIGN_IN_FIRST ] ] unless Routes.page_request?(request) && Routes.sign_in_here?(request)

          [ 302, { "location" => login_url(request), "content-type" => "text/plain" }, [ "" ] ]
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
          "#{app_origin(request)}#{mount_for(request)}/login?#{Rack::Utils.build_query(return_to: request.fullpath)}"
        end
    end
  end
end
