module Masks
  module Server
    require "test_helper"

    class RateLimitTest < ActionDispatch::IntegrationTest
      setup do
        host! host_for(@tenant)
        @actor = create_actor(@tenant)
        ::Rails.cache.clear
      end

      def attempt(identifier: @actor.nickname, password: "wrong", **headers)
        post "/login", params: { event: "identify", identifier: identifier }, as: :json
        post "/login", params: { event: "password", password: password }, as: :json, headers: headers

        response.status
      end

      def with_forgery_protection
        ActionController::Base.allow_forgery_protection = true
        yield
      ensure
        ActionController::Base.allow_forgery_protection = false
      end

      test "a flood without a csrf token is rate limited rather than refused as forgery" do
        limit = Throttle.limit(:account_attempt)

        with_forgery_protection do
          statuses = Array.new(limit + 2) { attempt }

          assert_equal :too_many_requests, Rack::Utils::SYMBOL_TO_STATUS_CODE.key(statuses.last),
                       "the last of #{statuses.length} attempts answered #{statuses.last}"
          assert_includes statuses, 429
        end
      end

      test "the limiter is what refuses, and it refuses before the password is checked" do
        limit = Throttle.limit(:account_attempt)

        limit.times { attempt }

        assert_equal 429, attempt(password: "password")
        assert_nil within(@tenant) { @actor.reload.last_login_at }
      end

      test "a flood records one limit.reached event for the budget, address, and window, not one per request" do
        limit = Throttle.limit(:account_attempt)

        (limit + 3).times { attempt }

        reached = within(@tenant) { Event.where(action: Event::LIMIT_REACHED).to_a }

        assert_equal 1, reached.size
        assert_equal "account_attempt", reached.first.details["limit"]
        assert_equal "127.0.0.1", reached.first.ip_address
      end

      test "the per-identifier budget is separate from the per-address one" do
        limit = Throttle.limit(:account_attempt)
        other = create_actor(@tenant, nickname: "second")

        limit.times { attempt }

        assert_equal 429, attempt
        assert_equal 200, attempt(identifier: other.nickname)
      end

      test "changing the identifier after a first factor passed counts the guesses against the account named" do
        attacker = create_actor(@tenant, nickname: "attacker", otp: true)
        limit = Throttle.limit(:account_attempt)

        post "/login", params: { event: "identify", identifier: attacker.nickname }, as: :json
        post "/login", params: { event: "password", password: "password" }, as: :json
        assert_response :ok

        limit.times { attempt }

        assert_equal 429, attempt
        assert within(@tenant) { Event.where(action: Event::LOGIN_REFUSED, actor: @actor).count } >= limit
      end

      test "authorization requests from one address are budgeted" do
        limit = Throttle.limit(:authorize)

        statuses = Array.new(limit + 1) do
          get "/authorize", params: { client_id: "nobody", response_type: "code" }
          response.status
        end

        assert_equal 429, statuses.last
      end

      test "app connections started from one address are budgeted" do
        limit = Throttle.limit(:handshake)

        statuses = Array.new(limit + 1) do
          get "/handshake", params: { resource: "https://app.example.com/mcp", redirect_uris: "https://app.example.com/cb",
                                      return_to: "https://app.example.com/", client_name: "App" }
          response.status
        end

        assert_equal 429, statuses.last
      end

      test "each API answers 429 once its budget is spent" do
        { token: %w[post /token], pushed_authorization: %w[post /par], device_authorization: %w[post /device_authorization],
          introspection: %w[post /introspect], revocation: %w[post /revoke], enrollment: %w[post /enrollments],
          scim: %w[get /scim/v2/Users], signal: %w[post /ssf/events], saml: %w[get /saml/sso],
          forward_auth: %w[get /forward-auth/start] }.each do |budget, (verb, path)|
          Throttle.limit(budget).times do
            process(verb, path)
            assert_not_equal 429, response.status, "#{path} refused a request inside its budget"
          end

          process(verb, path)
          assert_equal 429, response.status, "#{path} went past its budget"
        end
      end

      test "rewording the identifier does not open a fresh budget for the same account" do
        limit = Throttle.limit(:account_attempt)
        nickname = @actor.nickname
        email = "owner@example.com"
        within(@tenant) { @actor.update!(email: email) }
        variants = [ nickname, " #{nickname}", "#{nickname} ", email, email.upcase, "\t#{nickname}" ].cycle

        limit.times { attempt(identifier: variants.next) }

        assert_equal 429, attempt(identifier: "  #{nickname}\t")
      end

      test "one tenant cannot exhaust another's budget" do
        limit = Throttle.limit(:account_attempt)
        elsewhere = Tenant.create!(subdomain: "acme-#{SecureRandom.hex(4)}", name: "Acme")
        theirs = create_actor(elsewhere)

        limit.times { attempt }
        assert_equal 429, attempt

        host! host_for(elsewhere)
        assert_equal 200, attempt(identifier: theirs.nickname)
      end
    end
  end
end
