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
