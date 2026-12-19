require "cgi"
require "json"
require "net/http"
require "openssl"
require "uri"

PASSWORD = "a-long-enough-password-for-the-live-run-owner".freeze
HANDSHAKE_WAIT = 5.5

class Failed < StandardError; end

class Browser
  attr_reader :secret

  def initialize(origin)
    @origin = URI(origin)
    @cookies = {}
    @csrf = ""
    @secret = nil
  end

  def set_up!(token:)
    page = get("/login")
    fail!("the setup screen did not show: /login answered #{page.code}") unless page.code == "200" && page.body.include?("Set up")

    body = event("signup", token: token, nickname: "owner", email: "owner@example.invalid",
                           password: PASSWORD, password_confirmation: PASSWORD)
    fail!("the first account was not created", body) unless body["prompt"] == "protect"

    @secret = body.dig("protection", "otp", "secret").to_s.delete(" ")
    fail!("no authenticator secret was offered", body) if @secret.empty?

    body = event("protect:otp", code: fresh_totp)
    fail!("the authenticator code was not accepted", body) if body["warnings"].to_a.any?

    body = event("protect:done", kept: "1")
    fail!("the second factor was not finished", body) unless body["prompt"] == "setup-configure"

    body = event("setup-configure", called: "Live")
    fail!("setup did not settle", body) unless body["settled"]
  end

  def secret=(value)
    @secret = value
  end

  def spent_step=(value)
    @spent_step = value
  end

  def sign_in!
    get("/login")
    settle(event("identify", identifier: "owner"))
  end

  def another
    self.class.new(@origin.to_s).tap do |browser|
      browser.secret = secret
      browser.spent_step = @spent_step
    end
  end

  def account
    get("/")
  end

  def signed_in!
    sign_in! if get("/").code.start_with?("3")
  end

  def sign_out!
    get("/")
    response = request(Net::HTTP::Delete.new("/logout", "X-CSRF-Token" => @csrf, "Accept" => "text/html"))
    fail!("signing out answered #{response.code}") unless %w[200 302 303].include?(response.code)
  end

  def approve_handshake(url)
    page = get(path_of(url))
    fail!("the handshake screen answered #{page.code}: #{page.body[0, 300]}") unless page.code == "200"

    hid = field(page.body, "hid")
    shown = field(page.body, "shown")
    fail!("the handshake screen has no form to approve: #{page.body[0, 500]}") if hid.nil? || shown.nil?

    sleep HANDSHAKE_WAIT

    form = Net::HTTP::Post.new("/handshake", "Content-Type" => "application/x-www-form-urlencoded", "Accept" => "text/html")
    form.body = URI.encode_www_form("authenticity_token" => @csrf, "hid" => hid, "shown" => shown, "approve" => "yes")
    response = request(form)
    fail!("approving the handshake answered #{response.code}: #{response.body[0, 300]}") unless response.code.start_with?("3")

    response["location"]
  end

  def field(body, name)
    input = body.scan(/<input\b[^<>]*>/).find { |tag| tag.include?(%(name="#{name}")) }

    input && input[/\bvalue="([^"]+)"/, 1]
  end

  def authorize(url)
    away, page = follow(path_of(url))
    return away if away

    held = page.body[/data-auth="([^"]*)"/, 1]
    fail!("the browser was left on a page without a sign-in: #{page.code} #{page.body[0, 300]}") if held.nil?

    location = settle(JSON.parse(CGI.unescapeHTML(held)))
    fail!("the sign-in settled without sending the browser anywhere") if location.nil?

    away, page = follow(path_of(location))
    fail!("the browser was left on masks with #{page.code}: #{page.body[0, 300]}") if away.nil?

    away
  end

  def totp(at = Time.now.to_i)
    alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
    bits = secret.upcase.delete("=").each_char.map { |char| alphabet.index(char).to_s(2).rjust(5, "0") }.join
    key = [ bits[0, bits.size - bits.size % 8] ].pack("B*")
    digest = OpenSSL::HMAC.digest("SHA1", key, [ at / 30 ].pack("Q>"))
    offset = digest.bytes.last & 0x0f

    format("%06d", (digest[offset, 4].unpack1("N") & 0x7fffffff) % 1_000_000)
  end

  def fresh_totp
    step = Time.now.to_i / 30

    if @spent_step && step <= @spent_step
      sleep(((@spent_step + 1) * 30) - Time.now.to_f + 0.2)
      step = Time.now.to_i / 30
    end

    @spent_step = step
    totp(step * 30)
  end

  private

    def settle(body)
      rid = body["rid"]
      retried = 0

      until body["settled"]
        body = case body["prompt"]
        when "identify" then event("identify", rid: rid, identifier: "owner")
        when "first-factor" then event("password", rid: rid, password: PASSWORD)
        when "second-factor" then event("otp", rid: rid, code: fresh_totp)
        when "consent" then event("consent", rid: rid, approve: "1")
        when "signup" then fail!("masks has no account yet, so this stack is fresh: run without --attached", body)
        else fail!("the live run does not know how to answer the #{body['prompt'].inspect} prompt", body)
        end

        if body["warnings"] == [ "invalid-code" ] && (retried += 1) <= 3
          sleep(30 - (Time.now.to_i % 30) + 0.2)
          next
        end

        fail!("masks warned during the sign-in", body) if body["warnings"].to_a.any?
      end

      body["redirectTo"]
    end

    def follow(path, hops = 10)
      response = get(path)

      while response.code.start_with?("3")
        location = URI.join(@origin.to_s, response["location"])
        return [ location.to_s, nil ] unless same_origin?(location)

        fail!("too many redirects") if (hops -= 1).zero?

        response = get(path_of(location.to_s))
      end

      [ nil, response ]
    end

    def same_origin?(uri)
      uri.host == @origin.host && uri.port == @origin.port
    end

    def path_of(url)
      uri = URI.join(@origin.to_s, url)
      fail!("#{url} is not on masks") unless same_origin?(uri)

      "#{uri.path}#{"?#{uri.query}" if uri.query}"
    end

    def fail!(message, body = nil)
      detail = body && (body["warnings"].presence_or_nil || body["prompt"])

      raise Failed, [ message, detail && detail.inspect ].compact.join(": ")
    end

    def get(path)
      request(Net::HTTP::Get.new(path, "Accept" => "text/html"))
    end

    def event(name, rid: nil, **fields)
      path = rid ? "/login?rid=#{URI.encode_www_form_component(rid)}" : "/login"
      request = Net::HTTP::Post.new(path, "Content-Type" => "application/json", "Accept" => "application/json",
                                          "X-CSRF-Token" => @csrf)
      request.body = JSON.generate({ "event" => name }.merge(fields))
      response = request(request)

      JSON.parse(response.body)
    rescue JSON::ParserError
      fail!("masks answered the #{name} event with #{response.code} and no JSON: #{response.body.to_s[0, 200]}")
    end

    def request(request)
      request["Host"] = "#{@origin.host}:#{@origin.port}"
      request["Cookie"] = @cookies.map { |name, value| "#{name}=#{value}" }.join("; ") if @cookies.any?

      response = Net::HTTP.start("127.0.0.1", @origin.port) { |http| http.request(request) }

      response.get_fields("set-cookie").to_a.each do |cookie|
        name, value = cookie.split(";", 2).first.split("=", 2)
        @cookies[name] = value
      end

      if response["content-type"].to_s.include?("html")
        @csrf = response.body[/name="csrf-token" content="([^"]+)"/, 1] || @csrf
      end

      response
    end
end

class Array
  def presence_or_nil
    empty? ? nil : self
  end
end
