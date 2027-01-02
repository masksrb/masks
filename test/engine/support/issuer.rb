require "socket"
require "json"
require "jwt"
require "securerandom"
require "openssl"
require "base64"

class TestIssuer
  ALGORITHM = "RS256".freeze
  REASONS = { 400 => "Bad Request", 401 => "Unauthorized", 404 => "Not Found", 503 => "Service Unavailable" }.freeze

  Refusal = Struct.new(:status, :body)
  Raw = Struct.new(:status, :content_type, :body, :location)

  class << self
    def current
      @current ||= new
    end
  end

  PHOTO = "webp-bytes-stand-in".freeze

  def avatars(subdomain, subject = "actor-1")
    base = "#{url_for(subdomain)}/avatars/#{subject}"

    {
      "photo" => "#{base}/photo/#{'a' * 16}",
      "identicon" => "#{base}/identicon/#{'b' * 16}",
      "initials" => "#{base}/initials/#{'c' * 16}"
    }
  end

  attr_reader :port, :registrations, :deletions, :revocations, :refreshes, :signups
  attr_accessor :id_tokens, :forgotten, :role, :backchannel, :refresh_outage, :refresh_delay, :padding, :auth_time,
                :owner_name

  def initialize
    @owner_name = "Test Owner"
    @keys = {}
    @codes = {}
    @approvals = {}
    @registrations = []
    @deletions = []
    @revocations = []
    @signups = []
    @refreshes = []
    @backchannel = true
    @refresh_outage = false
    @refresh_delay = 0
    @padding = 0
    @id_tokens = :normal
    @forgotten = false
    @role = "member"
    @organization = nil
    @lock = Mutex.new
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @thread = Thread.new { serve }
  end

  def origin
    "http://127.0.0.1:#{port}"
  end

  def url_for(subdomain)
    "#{origin}/#{subdomain}"
  end

  def approve!(subdomain)
    token = SecureRandom.urlsafe_base64(24)

    @lock.synchronize { @approvals[token] = subdomain }
    token
  end

  def authorize!(location, scopes: %w[openid profile email catalog:read])
    query = URI.decode_www_form(URI.parse(location).query.to_s).each_with_object({}) do |(key, value), held|
      (held[key] ||= []) << value
    end
    code = SecureRandom.urlsafe_base64(24)

    @lock.synchronize do
      @codes[code] = {
        challenge: query.dig("code_challenge", 0),
        nonce: query.dig("nonce", 0),
        client_id: query.dig("client_id", 0),
        resource: query.dig("resource", 0),
        organization: query.dig("organization", 0),
        scopes: Array(scopes)
      }
    end

    { code: code, state: query.dig("state", 0), query: query }
  end

  def organization_claim(key = @organization)
    key && { "id" => "org-#{key}", "key" => key, "name" => key.capitalize, "role" => key == @organization ? role : "member" }
  end

  def organizations_claim
    @organization && [ @organization, "initech" ].uniq.map { |key| organization_claim(key) }
  end

  def last_registration
    @lock.synchronize { @registrations.last }
  end

  def key_for(subdomain)
    @lock.synchronize do
      @keys[subdomain] ||= { key: OpenSSL::PKey::RSA.generate(2048), kid: SecureRandom.uuid }
    end
  end

  def mint(subdomain:, audience:, subject: "actor-1", scopes: [], expires_in: 3600,
           tenant: nil, typ: "at+jwt", **extra)
    held = key_for(subdomain)

    JWT.encode({
      "iss" => url_for(subdomain),
      "sub" => subject,
      "aud" => audience,
      "exp" => Time.now.to_i + expires_in,
      "iat" => Time.now.to_i,
      "jti" => SecureRandom.uuid,
      "scope" => Array(scopes).join(" "),
      "tenant" => tenant || { "uuid" => "uuid-#{subdomain}", "subdomain" => subdomain }
    }.merge(extra).compact, held[:key], ALGORITHM, { kid: held[:kid], typ: typ })
  end

  private

    def serve
      loop do
        socket = @server.accept
        Thread.new { respond(socket) }
      end
    rescue IOError, Errno::EBADF
      nil
    end

    def respond(socket)
      line = socket.gets.to_s
      headers = {}

      while (header = socket.gets) && header.strip != ""
        name, value = header.split(":", 2)
        headers[name.to_s.strip.downcase] = value.to_s.strip
      end

      method, path = line.split(" ")
      length = headers["content-length"].to_i
      payload = length.positive? ? socket.read(length).to_s : ""
      bearer = headers["authorization"].to_s.split(" ").last

      found = case method
      when "POST" then post_for(path.to_s, payload, bearer)
      when "DELETE" then deleted(path.to_s, bearer)
      else get_for(path.to_s, bearer)
      end

      return raw(socket, found) if found.is_a?(Raw)

      code, payload = case found
      when nil then [ 404, { "error" => "not_found" } ]
      when Refusal then [ found.status, found.body ]
      else found["error"] ? [ 400, found ] : [ 200, found ]
      end

      body = JSON.generate(payload)
      status = code == 200 ? "200 OK" : "#{code} #{REASONS.fetch(code, 'Error')}"

      socket.print [
        "HTTP/1.1 #{status}",
        "Content-Type: application/json",
        "Content-Length: #{body.bytesize}",
        "Connection: close",
        "", body
      ].join("\r\n")
    rescue Errno::EPIPE, IOError
      nil
    ensure
      socket.close rescue nil
    end

    def raw(socket, found)
      status = found.status == 200 ? "200 OK" : "#{found.status} #{REASONS.fetch(found.status, 'Found')}"
      body = found.body.to_s

      socket.print ([
        "HTTP/1.1 #{status}",
        "Content-Type: #{found.content_type}",
        "Content-Length: #{body.bytesize}",
        found.location ? "Location: #{found.location}" : nil,
        "Connection: close",
        "", body
      ].compact).join("\r\n")
    end

    def deleted(path, bearer)
      return nil unless path =~ %r{\A/([^/]+)/register/([^/]+)\z}
      return unknown_registration if forgotten

      @lock.synchronize { @deletions << { subdomain: $1, client_id: $2, token: bearer } }

      {}
    end

    def get_for(path, bearer)
      case path
      when %r{\A/([^/]+)/\.well-known/openid-configuration\z} then discovery($1)
      when %r{\A/([^/]+)/\.well-known/jwks\.json\z} then jwks($1)
      when %r{\A/([^/]+)/userinfo\z} then userinfo($1, bearer)
      when %r{\A/([^/]+)/register/([^/]+)\z} then held($1, $2)
      when %r{\A/([^/]+)/avatars/([^/?]+)/photo} then photo(bearer)
      end
    end

    def held(subdomain, client_id)
      return unknown_registration if forgotten

      { "client_id" => client_id, "registration_client_uri" => "#{url_for(subdomain)}/register/#{client_id}" }
    end

    def unknown_registration
      Refusal.new(401, {
        "error" => "invalid_token",
        "error_description" => "a registration access token is required"
      })
    end

    def unknown_client
      Refusal.new(401, {
        "error" => "invalid_client",
        "error_description" => "no client is registered with that client_id"
      })
    end

    def post_for(path, payload, bearer)
      return registered($1, payload, bearer) if path =~ %r{\A/([^/]+)/register\z}
      return signed_up($1, payload) if path =~ %r{\A/([^/]+)/signup\z}
      return revoked(payload) if path =~ %r{\A/([^/]+)/revoke\z}
      return nil unless path =~ %r{\A/([^/]+)/token\z}
      return unknown_client if forgotten

      subdomain = $1
      form = URI.decode_www_form(payload).to_h

      return refreshed(subdomain, form) if form["grant_type"] == "refresh_token"

      pending = @lock.synchronize { @codes.delete(form["code"]) }

      return { "error" => "invalid_grant" } if pending.nil?
      return { "error" => "invalid_grant" } unless verifies?(pending, form["code_verifier"])

      granted(subdomain, pending)
    end

    def signed_up(subdomain, payload)
      form = URI.decode_www_form(payload).to_h

      return unknown_client unless form["client_id"] == "test-client"

      if form["email"].to_s.end_with?("@closed.example")
        return Refusal.new(403, { "error" => "access_denied", "error_description" => "this sign-in policy does not allow signup" })
      end

      if form["password"].to_s.length.between?(1, 7)
        return Refusal.new(400, { "error" => "invalid_request", "error_description" => "signup refused: short-password",
                                  "refusals" => [ { "field" => "password", "reason" => "short-password" } ] })
      end

      taken = @lock.synchronize { @signups.any? { |held| held["email"] == form["email"] } }

      if taken
        return Refusal.new(400, { "error" => "invalid_request", "error_description" => "signup refused: taken-email",
                                  "refusals" => [ { "field" => "email", "reason" => "taken-email" } ] })
      end

      @lock.synchronize { @signups << form.merge("subdomain" => subdomain) }

      answer = {
        "actor" => { "sub" => "actor-#{@signups.size + 1}", "email" => form["email"], "name" => form["name"],
                     "email_verified" => false }.compact,
        "status" => form.key?("password") ? "active" : "invited"
      }
      answer.merge!("session_transfer_token" => "transfer-#{SecureRandom.hex(8)}", "expires_in" => 60) if form["sign_in"] == "true"
      answer
    end

    def revoked(payload)
      @lock.synchronize { @revocations << URI.decode_www_form(payload).to_h }

      {}
    end

    def verifies?(pending, verifier)
      return false if verifier.nil? || verifier.empty?

      Base64.urlsafe_encode64(
        OpenSSL::Digest::SHA256.digest(verifier), padding: false
      ) == pending[:challenge]
    end

    def granted(subdomain, pending)
      audience = pending[:resource] || "#{url_for(subdomain)}/mcp"
      @organization = pending[:organization]

      {
        "access_token" => mint(subdomain: subdomain, scopes: pending[:scopes], audience: audience, **padded),
        "id_token" => id_token_for(subdomain, pending),
        "refresh_token" => SecureRandom.urlsafe_base64(24),
        "token_type" => "Bearer",
        "scope" => Array(pending[:scopes]).join(" "),
        "expires_in" => 3600
      }.compact
    end

    def id_token_for(subdomain, pending)
      return nil if id_tokens == :absent

      nonce = case id_tokens
      when :without_nonce then nil
      when :foreign_nonce then SecureRandom.urlsafe_base64(24)
      else pending[:nonce]
      end

      mint(subdomain: subdomain, audience: pending[:client_id], scopes: [], typ: "JWT",
           nonce: nonce, sid: "session-1", name: owner_name, auth_time: auth_time,
           preferred_username: "owner", email: "owner@example.invalid",
           email_verified: true, "masks:avatars" => avatars(subdomain), "org" => organization_claim)
    end

    def padded
      padding.positive? ? { "padding" => SecureRandom.alphanumeric(padding) } : {}
    end

    def refreshed(subdomain, form)
      return { "error" => "invalid_grant" } if form["refresh_token"].to_s.empty?

      @lock.synchronize { @refreshes << form["refresh_token"] }
      sleep refresh_delay if refresh_delay.positive?

      return Refusal.new(503, { "error" => "temporarily_unavailable" }) if refresh_outage

      {
        "access_token" => mint(subdomain: subdomain, scopes: %w[catalog:read],
                               audience: form["resource"] || "#{url_for(subdomain)}/mcp"),
        "refresh_token" => SecureRandom.urlsafe_base64(24),
        "token_type" => "Bearer",
        "scope" => "catalog:read",
        "expires_in" => 3600
      }
    end

    def registered(subdomain, payload, token)
      approved = @lock.synchronize { @approvals.delete(token) }

      return { "error" => "invalid_token" } unless approved == subdomain

      metadata = begin
        JSON.parse(payload)
      rescue JSON::ParserError
        {}
      end
      client_id = SecureRandom.uuid

      @lock.synchronize { @registrations << metadata }

      metadata.merge(
        "client_id" => client_id,
        "client_secret" => SecureRandom.urlsafe_base64(24),
        "registration_access_token" => SecureRandom.urlsafe_base64(24),
        "registration_client_uri" => "#{url_for(subdomain)}/register/#{client_id}"
      )
    end

    def userinfo(subdomain, bearer)
      return { "error" => "invalid_token" } if bearer.nil? || bearer.empty?

      {
        "sub" => "actor-1",
        "name" => owner_name,
        "preferred_username" => "owner",
        "email" => "owner@example.invalid",
        "email_verified" => true,
        "org" => organization_claim,
        "orgs" => organizations_claim
      }.compact
    end

    def photo(bearer)
      return Refusal.new(401, { "error" => "invalid_token" }) if bearer.nil? || bearer.empty?

      Raw.new(200, "image/webp", PHOTO)
    end

    def discovery(subdomain)
      url = url_for(subdomain)

      {
        "issuer" => url,
        "authorization_endpoint" => "#{url}/authorize",
        "token_endpoint" => "#{url}/token",
        "userinfo_endpoint" => "#{url}/userinfo",
        "jwks_uri" => "#{url}/.well-known/jwks.json",
        "registration_endpoint" => "#{url}/register",
        "handshake_endpoint" => "#{url}/handshake",
        "revocation_endpoint" => "#{url}/revoke",
        "end_session_endpoint" => "#{url}/logout",
        "backchannel_logout_supported" => backchannel,
        "backchannel_logout_session_supported" => backchannel,
        "introspection_endpoint" => "#{url}/introspect",
        "signup_endpoint" => "#{url}/signup",
        "organization_endpoint" => "#{url}/organizations",
        "avatar_endpoint" => "#{url}/avatars",
        "avatar_styles_supported" => %w[photo identicon initials],
        "avatar_sizes_supported" => [ 32, 64, 128, 256, 512 ],
        "tenant" => { "uuid" => "uuid-#{subdomain}", "subdomain" => subdomain }
      }
    end

    def jwks(subdomain)
      held = key_for(subdomain)

      { "keys" => [ JWT::JWK.new(held[:key], { kid: held[:kid], use: "sig", alg: ALGORITHM }).export ] }
    end
end
