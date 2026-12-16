module Masks
  module Server
    ENV["RAILS_ENV"] ||= "test"

    require File.expand_path("config/environment", Dir.pwd)
    require "rails/test_help"
    require_relative "support/offline"
    require_relative "support/signing_keys"
    require_relative "support/deployed"
    require_relative "support/pinned_connection_lock"

    SignInPolicy.attribute :proof_of_work, default: 0

    module TenantSetup
      extend ActiveSupport::Concern

      included do
        setup do
          @tenant = Tenant.create!(subdomain: "demo-#{SecureRandom.hex(4)}", name: "Demo")
        end
      end

      def other_tenant
        @other_tenant ||= Tenant.create!(subdomain: "acme-#{SecureRandom.hex(4)}", name: "Acme")
      end

      def postgres_only!
        skip "#{Dialect.database} has no row-level security. TriggerGuardTest covers what masks uses there." unless Dialect.database == :postgres
      end

      def assert_unscoped_sees_no_other_tenant(model, message = nil)
        if Dialect.database != :postgres
          assert_raises(Tenancy::Crossed, *message) { model.unscoped.to_a } if Tenancy.across_tenants { model.unscoped.exists? }
        else
          assert_equal 0, model.unscoped.count, message
        end
      end

      def within(tenant = @tenant, &block)
        Tenancy.switch(tenant, &block)
      end

      def with_masks_config(**settings)
        config = ::Rails.configuration.masks
        was = settings.keys.index_with { |key| config[key] }

        settings.each { |key, value| config[key] = value }
        yield
      ensure
        was&.each { |key, value| config[key] = value }
      end

      def with_mailer(from: "masks@example.com")
        held = ::Rails.configuration.masks.mail_from
        ::Rails.configuration.masks.mail_from = from
        yield
      ensure
        ::Rails.configuration.masks.mail_from = held
      end

      def create_actor(tenant = @tenant, nickname: "owner", password: "password", otp: nil, **attributes)
        manages = attributes[:scopes].to_s.include?(Scopes::MANAGE)

        attributes[:email] = "#{nickname}@example.invalid" if manages && !attributes.key?(:email)

        actor = within(tenant) { Actor.create!(nickname: nickname, password: password, **attributes) }

        enable_otp(actor, tenant) if otp.nil? ? manages : otp

        actor
      end

      def serve!(*resources, tenant: @tenant)
        within(tenant) do
          Client.create!(
            name: "Resource server #{SecureRandom.hex(2)}", client_id: SecureRandom.uuid,
            redirect_uris: [ OidcFlow::REDIRECT_URI ], resources: resources.flatten,
            approved_at: Time.current
          )
        end
      end

      def create_client(tenant = @tenant, **attributes)
        within(tenant) do
          Client.create!(
            name: attributes.delete(:name) || "Probe",
            client_id: SecureRandom.uuid,
            redirect_uris: [ OidcFlow::REDIRECT_URI ],
            token_endpoint_auth_method: "none",
            **attributes
          )
        end
      end

      def enable_otp(actor, tenant = @tenant)
        within(tenant) do
          actor.update!(otp_secret: ROTP::Base32.random, otp_enabled_at: Time.current)
          ROTP::TOTP.new(actor.reload.otp_secret)
        end
      end
    end

    module OidcFlow
      REDIRECT_URI = "https://probe.example.com/cb".freeze

      def host_for(tenant)
        "#{tenant.subdomain}.auth.test"
      end

      def origin_for(tenant)
        "http://#{host_for(tenant)}"
      end

      def issuer_for(tenant)
        Issuer.new(tenant, origin_for(tenant))
      end

      def register(tenant = @tenant, **metadata)
        host! host_for(tenant)

        post "/register",
             params: {
               client_name: "Probe",
               redirect_uris: [ REDIRECT_URI ],
               grant_types: [ "authorization_code", "refresh_token" ],
               scope: "openid profile email offline_access"
             }.merge(metadata).to_json,
             headers: { "CONTENT_TYPE" => "application/json" }

        JSON.parse(response.body)
      end

      def approve!(registration, tenant = @tenant)
        within(tenant) { Client.find_by!(client_id: registration["client_id"]).update!(approved_at: Time.current) }
        registration
      end

      def sign_in_as(actor, password: "password")
        post "/login", params: { event: "identify", identifier: actor.nickname }, as: :json
        post "/login", params: { event: "password", password: password }, as: :json
        body = JSON.parse(response.body)

        return body unless body["prompt"] == "second-factor" && body.dig("secondFactors", "otp")

        post "/login", params: { event: "otp", code: current_code(actor) }, as: :json
        JSON.parse(response.body)
      end

      def add_otp!(body)
        secret = body.dig("protection", "otp", "secret").to_s.delete(" ")

        post "/login", params: { event: "protect:otp", code: ROTP::TOTP.new(secret).now }, as: :json
        post "/login", params: { event: "protect:done", kept: "1" }, as: :json

        JSON.parse(response.body)
      end

      def hidden_value(name, body = response.body)
        body[/name="#{name}"[^>]*value="([^"]*)"/, 1]
      end

      def approve_handshake(body: response.body)
        params = { approve: "yes", hid: hidden_value("hid", body), shown: hidden_value("shown", body) }

        travel(HandshakesController::WAIT + 1.second) { post "/handshake", params: params }
      end

      def set_up!(tenant: @tenant, **params)
        post "/login", params: { event: "signup", token: tenant.setup_token!,
                                 nickname: "owner", email: "owner@example.invalid",
                                 password: "a-long-enough-password",
                                 password_confirmation: "a-long-enough-password" }.merge(params.except(:called)),
             as: :json

        add_otp!(JSON.parse(response.body))

        post "/login", params: { event: "setup-configure", called: params.fetch(:called, "Demo") }, as: :json

        JSON.parse(response.body)
      end

      def current_code(actor)
        Tenancy.switch(actor.tenant) do
          actor.reload.update_columns(otp_last_step: nil)
          ROTP::TOTP.new(actor.otp_secret).now
        end
      end

      def verifier
        @verifier ||= SecureRandom.urlsafe_base64(64)
      end

      def challenge
        Proof.digest(verifier)
      end

      def authorize(client_id:, resource: nil, **params)
        query = {
          response_type: "code",
          client_id: client_id,
          redirect_uri: REDIRECT_URI,
          scope: "openid profile email",
          code_challenge: challenge,
          code_challenge_method: "S256"
        }.merge(params).compact.to_a

        Array(resource).each { |value| query << [ "resource", value ] }

        get "/authorize?#{URI.encode_www_form(query)}"
        response
      end

      def auth_data
        raw = response.body[/data-auth="([^"]*)"/, 1]
        raw && JSON.parse(CGI.unescapeHTML(raw))
      end

      def current_rid
        auth_data&.dig("rid")
      end

      def login_forms
        response.body.scan(%r{<form[^>]*action="/login"[^>]*>.*?</form>}m)
      end

      def form_rids
        login_forms.map { |form| form[/name="rid"[^>]*value="([^"]*)"/, 1] }
      end

      def advance!(event, **updates)
        post "/login", params: { event: event, rid: current_rid, **updates }
        follow_redirect! while response.redirect? && URI.parse(response.location).host.to_s.end_with?(".auth.test")
        response
      end

      def consent!
        advance!("consent", approve: "yes")
      end

      def decline!
        advance!("decline")
      end

      def redirected
        Rack::Utils.parse_query(URI.parse(response.location).query)
      end

      def code_from
        redirected["code"]
      end

      def token(**params)
        body = params.compact.flat_map { |key, value| Array(value).map { |one| [ key.to_s, one.to_s ] } }

        post "/token",
             params: URI.encode_www_form(body),
             headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }

        JSON.parse(response.body)
      end

      def claims_in(jwt, tenant = @tenant)
        issuer = issuer_for(tenant)

        JWT.decode(jwt, nil, true, algorithms: SigningKey::ALGORITHMS) { |header| issuer.verification_key(header) }.first
      end

      def awaiting_consent?
        !response.redirect? && auth_data&.dig("prompt") == "consent"
      end

      def awaiting_login?
        !response.redirect? && %w[signup identify first-factor second-factor backup-code protect].include?(auth_data&.dig("prompt"))
      end

      def authorized_code(actor:, registration:, resource: nil, scope: "openid profile email offline_access")
        sign_in_as(actor)
        authorize(client_id: registration["client_id"], scope: scope, resource: resource)
        consent! if awaiting_consent?
        code_from
      end

      def manage_bearer(actor, console)
        sign_in_as(actor)
        authorize(client_id: console.client_id, scope: "openid masks:manage", resource: issuer_for(console.tenant).manage_resource)
        consent! if awaiting_consent?

        token(grant_type: "authorization_code", code: code_from, redirect_uri: REDIRECT_URI,
              code_verifier: verifier, client_id: console.client_id)["access_token"]
      end

      def manage(query, bearer:, **variables)
        post "/manage/graphql", params: { query: query, variables: variables }.to_json,
                                headers: { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "Bearer #{bearer}" }

        JSON.parse(response.body)
      end

      def access_token_for(actor:, registration:, resource: nil, **params)
        code = authorized_code(actor: actor, registration: registration, resource: resource)

        token(
          grant_type: "authorization_code",
          code: code,
          redirect_uri: REDIRECT_URI,
          code_verifier: verifier,
          client_id: registration["client_id"],
          client_secret: registration["client_secret"],
          **params
        )
      end
    end

    class ActiveSupport::TestCase
      include TenantSetup
      include Deployed

      setup { ::Rails.cache.clear }
      teardown { Tenancy.clear! }
    end

    class ActionDispatch::IntegrationTest
      include OidcFlow
      include Engine.routes.url_helpers
    end
  end
end
