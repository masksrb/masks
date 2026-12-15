module Masks
  module Server
    require "test_helper"

    class TenantIsolationTest < ActiveSupport::TestCase
      test "rows created under one tenant are invisible to another" do
        create_actor(@tenant, nickname: "owner")

        within(other_tenant) do
          assert_nil Actor.find_by(nickname: "owner")
          assert_equal 0, Actor.count
        end
      end

      test "row-level security hides rows even from an unscoped query" do
        create_actor(@tenant, nickname: "owner")

        within(other_tenant) do
          assert_unscoped_sees_no_other_tenant(Actor, "the database, not the default scope, must be what isolates tenants")
        end
      end

      test "switching restores the outer tenant on the way out" do
        within(@tenant) do
          within(other_tenant) do
            assert_equal other_tenant, Current.tenant
          end

          assert_equal @tenant, Current.tenant, "nesting must not blind the caller to its own rows"
        end
      end

      test "switching restores the outer tenant even when the block raises" do
        within(@tenant) do
          assert_raises(RuntimeError) do
            within(other_tenant) { raise "boom" }
          end

          assert_equal @tenant, Current.tenant
        end
      end

      test "a switch inside a transaction names the tenant for that transaction, and a switch outside one for the session" do
        postgres_only!

        local = []
        other = other_tenant

        ActiveSupport::Notifications.subscribed(->(*, payload) { local << payload[:binds]&.last }, "sql.active_record") do
          within(other) { Current.tenant }
        end

        assert_equal [ true, true ], local.select { |value| [ true, false ].include?(value) },
                     "a test runs inside a transaction, so both the switch in and the switch back are local to it"
      end

      test "a tenant cannot write a row belonging to another" do
        assert_raises(ActiveRecord::StatementInvalid) do
          within(other_tenant) do
            Actor.create!(nickname: "smuggled", password: "password", tenant_id: @tenant.id)
          end
        end
      end

      test "signing keys are per tenant" do
        mine = @tenant.ensure_signing_key!
        theirs = other_tenant.ensure_signing_key!

        assert_not_equal mine.kid, theirs.kid

        within(other_tenant) do
          assert_nil SigningKey.find_by(kid: mine.kid),
                     "one tenant must not be able to see another's signing key"
        end
      end
    end
  end
end
