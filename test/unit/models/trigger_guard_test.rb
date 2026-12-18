module Masks
  module Server
    require "test_helper"

    class TriggerGuardTest < ActiveSupport::TestCase
      setup do
        skip "this suite runs on Postgres, where RowLevelSecurityTest covers isolation" if Dialect.database == :postgres

        @connection = ApplicationRecord.connection
        @guard = Dialect.sqlite? ? SQLite : MySQL
      end

      test "every table carrying a tenant_id is guarded" do
        tables = @guard.guarded_tables(@connection)

        assert_includes tables, "actors"
        assert_empty @guard.unguarded(@connection)
      end

      test "every table carrying a tenant_id has a model that scopes itself to one" do
        ::Rails.application.eager_load!

        scoped = ApplicationRecord.descendants.select { |model| model.include?(TenantScoped) }.map(&:table_name)

        assert_empty @guard.guarded_tables(@connection) - scoped
      end

      test "every model that scopes itself to a tenant writes to a guarded table" do
        ::Rails.application.eager_load!

        scoped = ApplicationRecord.descendants.select { |model| model.include?(TenantScoped) }.map(&:table_name).uniq

        assert_empty scoped - @guard.guarded_tables(@connection)
      end

      test "a tenant cannot update or delete a row belonging to another" do
        actor = create_actor(@tenant, nickname: "owner")

        within(other_tenant) do
          assert_raises(ActiveRecord::StatementInvalid) { Actor.unscoped.where(id: actor.id).update_all(nickname: "taken") }
          assert_raises(ActiveRecord::StatementInvalid) { Actor.unscoped.where(id: actor.id).delete_all }
        end

        assert_equal "owner", within { actor.reload.nickname }
      end

      test "a write outside any tenant is refused" do
        assert_raises(ActiveRecord::StatementInvalid) do
          Actor.create!(nickname: "homeless", password: "password", tenant: @tenant)
        end
      end

      test "a row read from another tenant stops the request" do
        create_actor(@tenant, nickname: "owner")

        within(other_tenant) do
          assert_raises(Tenancy::Crossed) { Actor.unscoped.to_a }
        end

        assert_raises(Tenancy::Crossed) { Actor.unscoped.first }
      end

      test "a table that lost its guard stops the server before any tenant is entered" do
        skip "MySQL commits a transaction before DROP TRIGGER, so MySQLTriggerTest runs this outside one" if Dialect.mysql?

        @connection.execute("DROP TRIGGER masks_tenant_insert_actors")
        Tenancy.recheck!

        error = assert_raises(@guard::Unguarded) { within { flunk "entered a tenant with an unguarded table" } }

        assert_match "actors", error.message
      ensure
        @guard.guard!(@connection)
        Tenancy.recheck!
      end

      test "db:migrate puts a lost guard back when no migration is pending" do
        skip "MySQL commits a transaction before DROP TRIGGER, so MySQLTriggerTest runs this outside one" if Dialect.mysql?

        @connection.execute("DROP TRIGGER masks_tenant_insert_actors")

        ActiveRecord::Tasks::DatabaseTasks.migrate

        assert_empty @guard.unguarded(@connection)
      ensure
        @guard.guard!(@connection)
      end

      test "a migration that spans tenants may write to all of them" do
        actor = create_actor(@tenant, nickname: "owner")

        Tenancy.across_tenants { Actor.unscoped.where(id: actor.id).update_all(nickname: "renamed") }

        assert_equal "renamed", within { actor.reload.nickname }
      end

      test "deleting a tenant takes its rows with it" do
        create_actor(@tenant, nickname: "owner")

        within { @tenant.destroy! }

        assert_equal 0, Tenancy.across_tenants { Actor.unscoped.where(tenant_id: @tenant.id).count }
      end
    end
  end
end
