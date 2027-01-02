$LOAD_PATH.unshift File.expand_path("../../client/lib", __dir__)

ENV["RAILS_ENV"] = "test"

require "minitest/autorun"
require_relative "../support/offline"
require_relative "support/issuer"
require_relative "support/dummy"
require "rails/dom/testing"

class SwallowingCache < ActiveSupport::Cache::MemoryStore
  def read(*, **) = nil

  def write(*, **) = false
end

class RaisingCache < ActiveSupport::Cache::MemoryStore
  def read(*, **) = raise(IOError, "connection refused")

  def write(*, **) = raise(IOError, "connection refused")
end

class EngineTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::Assertions

  SUBDOMAIN = "demo".freeze
  HOST = "demo.app.test".freeze

  setup do
    Masks::Client.registry.clear!
    CREDENTIALS.clear!
    issuer.forgotten = false
    issuer.role = "member"
    issuer.backchannel = true
    configure!
  end

  def issuer
    TestIssuer.current
  end

  def configure!(**overrides)
    Masks::Rails.configure do |config|
      config.name = overrides.fetch(:name, "Catalog")
      config.issuer = overrides.fetch(:issuer, ->(request) { TestIssuer.current.url_for(request.host.split(".").first) })
      config.resource = overrides.fetch(:resource, ->(request) { "#{request.base_url}/mcp" })
      config.redirect_uri = overrides[:redirect_uri]
      config.credentials = overrides.fetch(:credentials, ->(request) { CREDENTIALS[request.host] })
      config.store = overrides.fetch(:store, ->(request, registration) { CREDENTIALS.write(request.host, registration) })
      config.forget = overrides.fetch(:forget, ->(request) { CREDENTIALS.forget!(request.host) })
      config.manages = overrides.fetch(:manages, ->(request) { true })
      config.resource_scopes = overrides.fetch(:resource_scopes, %w[catalog:read])
      config.scope = overrides.fetch(:scope, %w[openid profile email offline_access catalog:read])
      config.privileges = overrides.fetch(:privileges, { owner: { role: "owner" }, read: %w[catalog:read] })
      config.after_sign_in = overrides.fetch(:after_sign_in, "/")
      config.after_sign_out = overrides.fetch(:after_sign_out, "/")
      config.organization = overrides[:organization]
      config.organization_addresses = overrides[:organization_addresses]
      config.front_door = overrides[:front_door]
      config.cache = overrides.fetch(:cache) { ActiveSupport::Cache::MemoryStore.new }
    end
  end

  def connect!(host: HOST)
    CREDENTIALS.connect!(host)
  end
end

class EngineIntegrationTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  SUBDOMAIN = EngineTest::SUBDOMAIN
  HOST = EngineTest::HOST

  setup do
    Masks::Client.registry.clear!
    CREDENTIALS.clear!
    issuer.id_tokens = :normal
    issuer.forgotten = false
    issuer.role = "member"
    issuer.backchannel = true
    issuer.refresh_outage = false
    issuer.refresh_delay = 0
    issuer.padding = 0
    issuer.refreshes.clear
    configure!
  end

  def app
    Rails.application
  end

  def issuer
    TestIssuer.current
  end

  def host
    { "HTTP_HOST" => HOST }
  end

  def json
    JSON.parse(response.body)
  end

  def held_session(from = self)
    named = (0...Masks::Rails::SessionCookies::PIECES).map { |index| index.zero? ? "masks" : "masks-#{index}" }
    value = named.map { |name| from.cookies[name] }.take_while(&:present?).join

    Masks::Rails::SessionCookies.open(value, from.request.session["masks"]) || {}
  end

  def origin
    "http://#{HOST}"
  end

  def configure!(**overrides)
    Masks::Rails.configure do |config|
      config.name = overrides.fetch(:name, "Catalog")
      config.issuer = overrides.fetch(:issuer, ->(request) { TestIssuer.current.url_for(request.host.split(".").first) })
      config.resource = overrides.fetch(:resource, ->(request) { "#{request.base_url}/mcp" })
      config.redirect_uri = overrides[:redirect_uri]
      config.credentials = overrides.fetch(:credentials, ->(request) { CREDENTIALS[request.host] })
      config.store = overrides.fetch(:store, ->(request, registration) { CREDENTIALS.write(request.host, registration) })
      config.forget = overrides.fetch(:forget, ->(request) { CREDENTIALS.forget!(request.host) })
      config.manages = overrides.fetch(:manages, ->(request) { true })
      config.resource_scopes = overrides.fetch(:resource_scopes, %w[catalog:read])
      config.scope = overrides.fetch(:scope, %w[openid profile email offline_access catalog:read])
      config.privileges = overrides.fetch(:privileges, { owner: { role: "owner" }, read: %w[catalog:read] })
      config.after_sign_in = overrides.fetch(:after_sign_in, "/")
      config.after_sign_out = overrides.fetch(:after_sign_out, "/")
      config.organization = overrides[:organization]
      config.organization_addresses = overrides[:organization_addresses]
      config.front_door = overrides[:front_door]
      config.cache = overrides.fetch(:cache) { ActiveSupport::Cache::MemoryStore.new }
    end
  end

  def connect!
    CREDENTIALS.connect!(HOST)
  end

  def sign_in!
    connect!

    get "/auth", headers: host
    landed = issuer.authorize!(response.location)

    get "/auth/callback?code=#{landed[:code]}&state=#{landed[:state]}", headers: host
  end

  def shake_hands!
    post "/auth/handshake", headers: host

    started = URI.decode_www_form(URI.parse(response.location).query).to_h
    token = issuer.approve!(SUBDOMAIN)

    get "/auth/handshake/callback?initial_access_token=#{token}&state=#{started['state']}" \
        "&iss=#{CGI.escape(issuer.url_for(SUBDOMAIN))}", headers: host

    started
  end
end
