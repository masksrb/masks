module Masks
  module Server
    require "test_helper"

    class CaptchaTest < ActiveSupport::TestCase
      JSON_TYPE = { "Content-Type" => "application/json" }.freeze

      def captcha(klass)
        klass.new(site_key: "site-key", secret: "secret-key")
      end

      def passes?(klass, action: "sign_in", host: "id.example.com")
        captcha(klass).passes?("a-token", ip_address: "203.0.113.9", host: host, action: action)
      end

      test "a tenant has a captcha only with a known service, a site key, and a secret" do
        tenant = Tenant.new(captcha_service: "hcaptcha", captcha_site_key: "site-key", captcha_secret: "secret-key")

        assert_kind_of Captchas::Hcaptcha, Captcha.for(tenant)
        assert_nil Captcha.for(Tenant.new(captcha_service: "hcaptcha", captcha_site_key: "site-key"))
        assert_nil Captcha.for(Tenant.new(captcha_service: "nothing", captcha_site_key: "site-key", captcha_secret: "secret-key"))
        assert_nil Captcha.for(nil)
      end

      test "an unknown service cannot be saved on a tenant" do
        tenant = Tenant.new(subdomain: "captcha", name: "Captcha", captcha_service: "nothing")

        assert_not tenant.valid?
        assert tenant.errors.key?(:captcha_service)
      end

      test "hcaptcha checks the answer, the address, and the site key" do
        stub = stub_request(:post, "https://api.hcaptcha.com/siteverify")
               .with(body: { "secret" => "secret-key", "response" => "a-token", "remoteip" => "203.0.113.9", "sitekey" => "site-key" })
               .to_return(status: 200, headers: JSON_TYPE, body: { success: true, hostname: "id.example.com" }.to_json)

        assert passes?(Captchas::Hcaptcha)
        assert_requested stub
      end

      test "the reCAPTCHA checkbox posts to Google" do
        stub_request(:post, "https://www.google.com/recaptcha/api/siteverify")
          .with(body: hash_including("secret" => "secret-key", "response" => "a-token"))
          .to_return(status: 200, headers: JSON_TYPE, body: { success: true, hostname: "id.example.com" }.to_json)

        assert passes?(Captchas::Recaptcha)
      end

      test "reCAPTCHA scores pass at 0.5 for the action the page asked for" do
        answer = ->(score, action) { { success: true, hostname: "id.example.com", score: score, action: action }.to_json }
        url = "https://www.google.com/recaptcha/api/siteverify"

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: answer.call(0.7, "sign_in"))
        assert passes?(Captchas::RecaptchaScore)

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: answer.call(0.3, "sign_in"))
        assert_not passes?(Captchas::RecaptchaScore)

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: answer.call(0.9, "signup"))
        assert_not passes?(Captchas::RecaptchaScore)
      end

      test "Friendly Captcha sends the API key in a header and reads the origin it was solved at" do
        stub = stub_request(:post, "https://eu.frcapi.com/api/v2/captcha/siteverify")
               .with(headers: { "X-API-Key" => "secret-key", "Content-Type" => "application/json" },
                     body: { response: "a-token", sitekey: "site-key" }.to_json)
               .to_return(status: 200, headers: JSON_TYPE,
                          body: { success: true, data: { challenge: { origin: "https://id.example.com" } } }.to_json)

        assert passes?(Captchas::FriendlyCaptchaEu)
        assert_not passes?(Captchas::FriendlyCaptchaEu, host: "elsewhere.example")
        assert_requested stub, times: 2
      end

      test "MTCaptcha checks the token with a GET and reads the host from the token" do
        stub_request(:get, "https://service.mtcaptcha.com/mtcv1/api/checktoken")
          .with(query: { privatekey: "secret-key", token: "a-token" })
          .to_return(status: 200, headers: JSON_TYPE, body: { success: true, tokeninfo: { hostname: "id.example.com" } }.to_json)

        assert passes?(Captchas::Mtcaptcha)
      end

      test "Turnstile's test keys pass on any host, and a real key's answer has to match it" do
        url = "https://challenges.cloudflare.com/turnstile/v0/siteverify"

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: {
          success: true, hostname: "example.com", metadata: { result_with_testing_key: true }
        }.to_json)
        assert passes?(Captchas::Turnstile)

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: { success: true, hostname: "example.com" }.to_json)
        assert_not passes?(Captchas::Turnstile)
      end

      test "Prosopo checks the token with the secret and the address and reads the host it was solved on" do
        stub = stub_request(:post, "https://api.prosopo.io/siteverify")
               .with(headers: { "Content-Type" => "application/json" },
                     body: { secret: "secret-key", token: "a-token", ip: "203.0.113.9" }.to_json)
               .to_return(status: 200, headers: JSON_TYPE, body: { status: "ok", verified: true, hostname: "id.example.com" }.to_json)

        assert passes?(Captchas::Prosopo)
        assert_not passes?(Captchas::Prosopo, host: "elsewhere.example")
        assert_requested stub, times: 2
      end

      test "Prosopo's test keys pass on any host, and an answer that is not verified fails" do
        url = "https://api.prosopo.io/siteverify"

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: { status: "ok", verified: true, testKey: true, hostname: "localhost" }.to_json)
        assert passes?(Captchas::Prosopo, host: "elsewhere.example")

        stub_request(:post, url).to_return(status: 200, headers: JSON_TYPE, body: { status: "ok", verified: false, hostname: "id.example.com" }.to_json)
        assert_not passes?(Captchas::Prosopo)
      end

      test "Prosopo refuses a verified answer that names no host" do
        stub_request(:post, "https://api.prosopo.io/siteverify")
          .to_return(status: 200, headers: JSON_TYPE, body: { status: "ok", verified: true }.to_json)

        assert_not passes?(Captchas::Prosopo)
      end

      test "a service that answers with an error cannot be reached" do
        stub_request(:post, "https://challenges.cloudflare.com/turnstile/v0/siteverify").to_return(status: 500)

        assert_raises(Captcha::Unreachable) { passes?(Captchas::Turnstile) }
      end

      test "an answer longer than any service writes is refused without asking" do
        assert_not captcha(Captchas::Turnstile).passes?("x" * 9.kilobytes, ip_address: nil, host: nil, action: "sign_in")
      end

      test "each service names the hosts its widget loads from" do
        Captcha.services.each do |klass|
          assert klass.hosts[:script].any?, "#{klass.label} names no script host"
          assert klass.signup_url.start_with?("https://"), "#{klass.label} names no place to get keys"
        end
      end
    end
  end
end
