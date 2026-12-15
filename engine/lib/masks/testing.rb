module Masks
  module Testing
    class << self
      attr_accessor :actor, :token
    end

    Token = Struct.new(:actor, :scopes, :client, :issued) do
      def jwt_for(request)
        origin = Routes.issuer_origin(request)
        return nil if origin.nil?

        issued[origin] ||= Server::Tenancy.switch(actor.tenant) do
          issuer = Server::Issuer.new(actor.tenant, origin)
          Server::AccessToken.issue!(issuer: issuer, actor: actor, client: client, scopes: scopes, audience: []).jwt
        end
      end
    end

    class Middleware
      def initialize(app)
        @app = app
      end

      def call(env)
        token = Testing.token
        actor = Testing.actor
        jwt = token.jwt_for(ActionDispatch::Request.new(env)) if token && !env.key?("HTTP_AUTHORIZATION") && !env.key?(Routes::ACTOR)

        if jwt
          env["HTTP_AUTHORIZATION"] = "Bearer #{jwt}"
        elsif actor && !env.key?(Routes::ACTOR)
          env[Routes::ACTOR] = actor
        end

        @app.call(env)
      end
    end

    def self.included(base)
      if base.respond_to?(:teardown)
        base.teardown { Masks::Testing.forget! }
      elsif base.respond_to?(:after)
        base.after { Masks::Testing.forget! }
      end
    end

    def self.forget!
      self.actor = nil
      self.token = nil
    end

    def sign_in(who = "ada", **attributes)
      signed = who.is_a?(Server::Actor) ? who : actor(who, **attributes)

      Testing.actor = signed
      Testing.token = nil
      test_request&.env&.store(Routes::ACTOR, signed)

      signed
    end

    def sign_out
      Testing.forget!
      test_request&.env&.delete(Routes::ACTOR)
    end

    def with_token(scopes:, client: nil, actor: nil)
      held = actor || Testing.actor || self.actor

      Testing.token = Token.new(held, Server::Scopes.join(scopes), client, {})
    end

    def actor(nickname = "ada", **attributes)
      Server::Tenancy.switch(masks_tenant) do
        Server::Actor.find_by(nickname: nickname.to_s) ||
          Server::Actor.create!(nickname: nickname.to_s, password: SecureRandom.base58(24), **attributes)
      end
    end

    def masks_tenant
      subdomain = ::Rails.configuration.masks.tenant.presence
      raise "config.masks.tenant names the tenant a test signs in to, and it is not set" if subdomain.nil?

      Server::Tenant.active.find_by(subdomain: subdomain) || Server::Tenant.create!(subdomain: subdomain, name: subdomain)
    end

    def assert_event(action, actor: nil, **details)
      held, recorded = masks_events(action, actor: actor, **details)

      return if held

      fail_event("no #{action} event was recorded for the tenant; it holds #{recorded.empty? ? 'no events' : recorded.join(', ')}")
    end

    def assert_no_event(action, actor: nil, **details)
      held, _recorded = masks_events(action, actor: actor, **details)

      fail_event("a #{action} event was recorded for the tenant") if held
    end

    private

      def masks_events(action, actor:, **details)
        Server::Tenancy.switch(masks_tenant) do
          scope = Server::Event.where(action: action.to_s)
          scope = scope.where(actor_id: actor.id) if actor
          wanted = details.deep_stringify_keys
          held = if details.none? then scope.exists?
          elsif Server::Dialect.sqlite? then scope.any? { |event| Server::Dialect.contains?(event.details, wanted) }
          elsif Server::Dialect.mysql? then scope.exists?([ "JSON_CONTAINS(details, ?)", wanted.to_json ])
          else scope.exists?([ "details @> ?", wanted.to_json ])
          end

          [ held, Server::Event.distinct.pluck(:action).sort ]
        end
      end

      def fail_event(message)
        raise(defined?(Minitest::Assertion) ? Minitest::Assertion : RuntimeError, message)
      end

      def test_request
        request = instance_variable_get(:@request) if instance_variable_defined?(:@request)
        request if request.respond_to?(:env)
      end
  end
end
