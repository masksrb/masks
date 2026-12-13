module Masks
  module Server
    require "test_helper"

    class SeedsTest < ActiveSupport::TestCase
      def seed(&block)
        within { Seeds.apply!(&block) }
      end

      setup do
        @ada = create_actor(nickname: "ada")
      end

      test "a client is registered once and updated on the next run" do
        said = seed do
          client "shop-mobile", name: "Shop app", redirect_uris: [ "shop://callback" ], scopes: %i[openid profile orders]
        end

        client = within { Client.find_by!(client_id: "shop-mobile") }
        assert_equal "Shop app", client.name
        assert_equal [ "shop://callback" ], client.redirect_uris
        assert_equal Scopes.join(%w[openid profile orders]), client.allowed_scopes
        assert client.approved?
        assert_match "has the client secret", said.first

        said = seed { client "shop-mobile", name: "Shop", redirect_uris: [ "shop://callback", "shop://other" ] }

        assert_empty said

        within do
          assert_equal "Shop", client.reload.name
          assert_equal [ "shop://callback", "shop://other" ], client.redirect_uris
        end
      end

      test "a client from a preset, a group, and the tenant's settings" do
        seed do
          settings name: "Shop", accent_color: "#3355aa"
          group :staff, name: "Staff", members: [ "ada" ]
          client :grafana, preset: :grafana, url: "https://grafana.example.com", allowed_groups: [ :staff ]
        end

        within do
          assert_equal "Shop", @tenant.reload.name
          assert_equal %w[staff], @ada.reload.group_labels
          grafana = Client.find_by!(client_id: "grafana")
          assert_equal [ "https://grafana.example.com/login/generic_oauth" ], grafana.redirect_uris
          assert_equal %w[staff], grafana.allowed_groups
        end
      end

      test "a tenant block names which tenant is seeded" do
        subdomain = other_tenant.subdomain

        seed do
          tenant subdomain do
            client "wiki", redirect_uris: [ "https://wiki.example.com/cb" ]
          end
        end

        assert within(other_tenant) { Client.exists?(client_id: "wiki") }
        assert_not within { Client.exists?(client_id: "wiki") }
      end

      test "a manager is invited with the manage scope, and the link is printed once" do
        said = seed { manager "grace@example.com" }

        grace = within { Actor.locate("grace@example.com") }
        assert_equal "grace", grace.nickname
        assert grace.owns?
        assert_not grace.activated?
        assert_equal 1, said.size
        assert_match %r{grace@example.com sets a password at /invite/\S+ within 1 week}, said.first

        said = seed { manager "grace@example.com", nickname: "grace" }

        assert_match "grace@example.com holds an invitation until", said.first
        assert_equal 1, within { Invitation.where(actor_id: grace.id).count }
      end

      test "a manager who already has an account gains the manage scope and no link" do
        within { @ada.update!(email: "ada@example.com") }

        said = seed { manager "ada@example.com" }

        assert_empty said
        assert within { @ada.reload.owns? }
        assert within { @ada.activated? }
      end

      test "a seeded password and authenticator app let the manager sign in at once" do
        secret = ROTP::Base32.random

        said = seed { manager "grace@example.com", password: "a-seeded-password", otp_secret: secret }

        assert_equal [ "#{@tenant.subdomain}: grace@example.com signs in with the seeded password and the seeded authenticator app." ], said

        within do
          grace = Actor.locate("grace@example.com")
          assert grace.activated?
          assert grace.otp?
          assert grace.email_verified_at.present?
          assert_equal grace, Actor.authenticate("grace", "a-seeded-password")
          assert grace.verify_otp(ROTP::TOTP.new(secret).now)
          assert_nil @tenant.reload.setup_token
        end
        assert @tenant.set_up?
      end

      test "a seeded password is the first password only, and a later run leaves it alone" do
        seed { manager "grace@example.com", password: "the-first-password" }
        said = seed { manager "grace@example.com", password: "another-password" }

        assert_empty said
        within { assert_equal "grace", Actor.authenticate("grace", "the-first-password")&.nickname }
      end

      test "password_env and otp_secret_env read the variables they name, and stop when one is empty" do
        ENV.update("SEED_PASSWORD" => "a-seeded-password", "SEED_OTP" => ROTP::Base32.random)

        seed { manager "grace@example.com", password_env: "SEED_PASSWORD", otp_secret_env: "SEED_OTP" }

        within { assert Actor.locate("grace@example.com").otp? }

        error = assert_raises(Declared::Invalid) { seed { manager "hal@example.com", password_env: "SEED_MISSING" } }
        assert_match "SEED_MISSING holds no password for hal@example.com", error.message
      ensure
        ENV.delete("SEED_PASSWORD")
        ENV.delete("SEED_OTP")
      end

      test "a password the sign-in policy refuses stops the seed" do
        error = assert_raises(Declared::Invalid) { seed { manager "grace@example.com", password: "short" } }

        assert_match "refuses the seeded password (short-password)", error.message
      end

      test "in production a seeded password needs the public address, since no setup screen keeps one" do
        with_masks_config(pin_origin: true) do
          error = assert_raises(Declared::Invalid) { seed { manager "grace@example.com", password: "a-seeded-password" } }
          assert_match "config.masks.public_origin_template", error.message

          with_masks_config(public_origin_template: "https://auth.example.test") do
            seed { manager "grace@example.com", password: "a-seeded-password" }
          end
        end

        within { assert Actor.locate("grace@example.com").activated? }
      end

      test "an actor is seeded with a password and scopes, and a later run leaves the password alone" do
        said = seed { actor "sam", email: "sam@example.com", password: "a-seeded-password", scopes: %w[orders] }

        assert_equal [ "#{@tenant.subdomain}: sam@example.com signs in with the seeded password." ], said

        within do
          sam = Actor.locate("sam")
          assert_equal "sam@example.com", sam.email
          assert sam.holds?("orders")
          assert_not sam.manages?
          assert_equal sam, Actor.authenticate("sam", "a-seeded-password")
        end

        assert_empty seed { actor "sam", password: "another-password" }
        within { assert_equal "sam", Actor.authenticate("sam", "a-seeded-password")&.nickname }
      end

      test "a policy entry creates the tenant's default policy and opens signup" do
        seed { policy signup: true, email: "required" }

        within do
          policy = @tenant.reload.sign_in_policy
          assert_equal "default", policy.key
          assert policy.signup
          assert_equal SignInPolicy::REQUIRED, policy.email
        end

        seed { policy signup: false }

        within { assert_not @tenant.reload.sign_in_policy.signup }
        assert_equal 1, within { SignInPolicy.count }
      end

      test "a policy key masks does not read stops the seed" do
        error = assert_raises(Declared::Invalid) { seed { policy colour: "red" } }

        assert_match "colour", error.message
      end

      test "with manage off, a tenant is set up as soon as it exists" do
        with_masks_config(manage: false) do
          subdomain = "fresh-#{SecureRandom.hex(4)}"
          with_masks_config(tenant: subdomain) { Seeds.apply! { settings name: "Fresh" } }

          assert Tenant.active.find_by!(subdomain: subdomain).set_up?
        end
      end

      test "a manager's nickname comes from the address unless the seed names one" do
        seed do
          manager "first.last+shop@example.com"
          manager "ops@example.com", nickname: "operations"
        end

        within do
          assert_equal "first.lastshop", Actor.locate("first.last+shop@example.com").nickname
          assert_equal "operations", Actor.locate("ops@example.com").nickname
        end
      end

      test "the declared tenant is created when it is missing, and seeded" do
        subdomain = "fresh-#{SecureRandom.hex(4)}"

        said = with_masks_config(tenant: subdomain) { Seeds.apply! { manager "grace@example.com" } }

        fresh = Tenant.active.find_by!(subdomain: subdomain)
        assert_match "#{subdomain}: grace@example.com sets a password", said.first
        assert within(fresh) { Actor.locate("grace@example.com").owns? }
        assert_not fresh.set_up?
      end

      test "a setting masks does not read stops the seed" do
        error = assert_raises(Declared::Invalid) { seed { client "wiki", colour: "red" } }

        assert_match "colour", error.message
      end
    end
  end
end
