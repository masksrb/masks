module Masks
  module Testing
    class << self
      attr_accessor :actor
    end

    class Middleware
      def initialize(app)
        @app = app
      end

      def call(env)
        actor = Testing.actor
        env[Routes::ACTOR] = actor if actor && !env.key?(Routes::ACTOR)

        @app.call(env)
      end
    end

    def self.included(base)
      if base.respond_to?(:teardown)
        base.teardown { Masks::Testing.actor = nil }
      elsif base.respond_to?(:after)
        base.after { Masks::Testing.actor = nil }
      end
    end

    def sign_in(who = "ada", **attributes)
      signed = who.is_a?(Server::Actor) ? who : actor(who, **attributes)

      Testing.actor = signed
      test_request&.env&.store(Routes::ACTOR, signed)

      signed
    end

    def sign_out
      Testing.actor = nil
      test_request&.env&.delete(Routes::ACTOR)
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

    private

      def test_request
        request = instance_variable_get(:@request) if instance_variable_defined?(:@request)
        request if request.respond_to?(:env)
      end
  end
end
