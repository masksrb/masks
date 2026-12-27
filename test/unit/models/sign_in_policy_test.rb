module Masks
  module Server
    require "test_helper"

    class SignInPolicyTest < ActiveSupport::TestCase
      def policy(**attributes)
        within { SignInPolicy.new({ key: "customers", name: "Customers" }.merge(attributes)) }
      end

      def valid?(held)
        within { held.valid? }
      end

      test "masks' built-in default is invitation only, asks for an email, and requires nothing more" do
        held = SignInPolicy.default

        refute held.signup
        assert held.requires?(:email)
        refute held.asks?(:phone)
        refute held.second_factor_required
        assert_equal Scopes::STANDARD, held.signup_scope_list
      end

      test "a client names its own policy, falls back to the tenant's, and then to the built-in one" do
        own = within { policy(key: "own", name: "Own").tap(&:save!) }
        tenant_wide = within { policy(key: "wide", name: "Wide").tap(&:save!) }
        client = create_client(@tenant)

        assert_equal "default", within { SignInPolicy.for(client: client).key }

        @tenant.update!(sign_in_policy: tenant_wide)
        assert_equal "wide", within { SignInPolicy.for(client: client.reload, tenant: @tenant.reload).key }

        within { client.update!(sign_in_policy: own) }
        assert_equal "own", within { SignInPolicy.for(client: client.reload, tenant: @tenant).key }

        within { own.update!(archived_at: Time.current) }
        assert_equal "wide", within { SignInPolicy.for(client: client.reload, tenant: @tenant).key }
      end

      test "signup may never grant a masks: scope" do
        held = policy(signup_scopes: "openid masks:manage")

        refute valid?(held)
        assert_includes held.errors.attribute_names, :signup_scopes
      end

      test "an account has to be named by something" do
        held = policy(nickname: "off", email: "off")

        refute valid?(held)
      end

      test "a tenant that names accounts by email cannot have a policy that does not require one" do
        @tenant.update!(named_by: Tenant::EMAIL)

        refute valid?(policy(email: "optional"))
        assert valid?(policy(email: "required"))
      end

      test "confirming by email needs an email, and so does hiding who has an account" do
        refute valid?(policy(email: "optional", confirmation: "code"))
        refute valid?(policy(email: "optional", hidden: true))
        assert valid?(policy(email: "required", confirmation: "link", hidden: true))
      end

      test "a password cannot be shorter than masks allows" do
        refute valid?(policy(password_minimum: 4))
        assert valid?(policy(password_minimum: 12))
      end

      test "a required second factor needs something other than backup codes to be offered" do
        refute valid?(policy(second_factor_required: true, second_factors: [ "backup_codes" ]))
        assert valid?(policy(second_factor_required: true, second_factors: %w[passkey backup_codes]))
      end

      test "there is always at least one way to sign in, and only ones masks knows" do
        refute valid?(policy(first_factors: []))
        refute valid?(policy(first_factors: [ "carrier-pigeon" ]))
      end

      test "email domains are kept bare and lower case, and admit only those" do
        held = policy(email_domains: [ " @Example.com ", "example.com", "other.org" ])

        assert_equal %w[example.com other.org], held.email_domains
        assert held.admits?("ada@EXAMPLE.com")
        refute held.admits?("ada@elsewhere.net")
        assert policy.admits?("anyone@anywhere.test")
      end

      test "a policy accepts a session unless it says otherwise, and only a session or a token" do
        assert_equal [ "session" ], policy.accepts
        assert policy.accepts?(:session)
        refute policy.accepts?(:token)

        held = policy(accepts: [ " Token ", "token", "session" ])

        assert_equal %w[token session], held.accepts
        assert valid?(held)
        refute valid?(policy(accepts: []))
        refute valid?(policy(accepts: %w[cookie]))
      end

      test "a policy names the first thing a session falls short on" do
        now = Time.current
        session = Session.new(first_factor: "password", amr: %w[pwd], authenticated_at: now - 2.hours, last_seen_at: now - 20.minutes)

        assert_nil policy.session_shortfall(session, now)
        assert_equal :first_factor, policy(first_factors: %w[passkey]).session_shortfall(session, now)
        assert_equal :age, policy(session_lifetime: 3600).session_shortfall(session, now)
        assert_nil policy(session_lifetime: 3 * 3600).session_shortfall(session, now)
        assert_equal :idle, policy(session_idle_timeout: 600).session_shortfall(session, now)
        assert_nil policy(session_idle_timeout: 1800).session_shortfall(session, now)

        session.longest_idle = 2400
        assert_equal :idle, policy(session_idle_timeout: 1800).session_shortfall(session, now)
        session.longest_idle = 0
        assert_equal :second_factor, policy(second_factor_required: true).session_shortfall(session, now)

        session.amr = %w[pwd otp mfa]

        assert_nil policy(second_factor_required: true).session_shortfall(session, now)
      end

      test "a policy tightened by another keeps its own rules and takes the stricter session ones" do
        base = policy(signup: true, first_factors: %w[password passkey email_code], session_lifetime: 7200)
        path = policy(key: "staff", name: "Staff", first_factors: %w[passkey provider], second_factor_required: true,
                      session_lifetime: 3600, session_idle_timeout: 600)
        held = base.tightened_by(path)

        assert held.signup
        assert_equal %w[passkey], held.first_factors
        assert held.second_factor_required
        assert_equal 3600, held.session_lifetime
        assert_equal 600, held.session_idle_timeout
        assert_equal %w[password passkey email_code], base.first_factors

        assert_equal 7200, base.tightened_by(policy(session_lifetime: 86_400)).session_lifetime
        assert_equal %w[password], policy(first_factors: %w[password]).tightened_by(policy(first_factors: %w[provider])).first_factors
        refute base.tightened_by(policy).second_factor_required
      end

      test "a session that does not record its first factor falls short" do
        session = Session.new(amr: [], authenticated_at: Time.current, last_seen_at: Time.current)

        assert_equal :first_factor, policy.session_shortfall(session)
      end

      test "policies are kept per tenant" do
        within { policy.save! }

        assert_equal 0, within(other_tenant) { SignInPolicy.count }
      end
    end
  end
end
