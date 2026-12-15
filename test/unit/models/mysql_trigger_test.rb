module Masks
  module Server
    require "test_helper"

    module PretendsToServe
      mattr_accessor :serving, default: false

      def guards_ownership?
        PretendsToServe.serving || super
      end
    end

    Tenancy.singleton_class.prepend(PretendsToServe)

    class MySQLTriggerTest < ActiveSupport::TestCase
      self.use_transactional_tests = false

      SERVING = "masks_serving_test".freeze
      ROLE = "masks_trigger_role_test".freeze

      setup do
        skip "this suite runs on MySQL" unless Dialect.mysql?

        @connection = ApplicationRecord.connection
      end

      teardown do
        if Dialect.mysql?
          MySQL.guard!(@connection)
          Tenancy.recheck!
          @connection.execute("DROP USER IF EXISTS #{@connection.quote(SERVING)}@'%'")
          @connection.execute("DROP ROLE IF EXISTS #{@connection.quote(ROLE)}")
        end

        @tenant.destroy
      end

      test "a table that lost its guard stops the server before any tenant is entered" do
        @connection.execute("DROP TRIGGER masks_tenant_insert_actors")
        Tenancy.recheck!

        error = assert_raises(MySQL::Unguarded) { within { flunk "entered a tenant with an unguarded table" } }

        assert_match "actors", error.message
      end

      test "a guard whose body was changed counts as missing, and migrating writes it again" do
        @connection.execute("DROP TRIGGER masks_tenant_update_actors")
        @connection.execute("CREATE TRIGGER masks_tenant_update_actors BEFORE UPDATE ON actors FOR EACH ROW BEGIN END")

        assert_equal [ "actors" ], MySQL.unguarded(@connection)

        MySQL.guard!(@connection)

        assert_empty MySQL.unguarded(@connection)
      end

      test "the serving user masks:grants hands out cannot drop a guard" do
        @connection.execute("CREATE USER #{@connection.quote(SERVING)}@'%' IDENTIFIED BY 'serving'")
        DatabaseGrants.grant!(@connection, SERVING)

        serving = @connection.class.new(@connection.pool.db_config.configuration_hash.merge(username: SERVING, password: "serving"))

        assert MySQL.drops_triggers?(@connection), "the test database connects as a user holding TRIGGER"
        assert_not MySQL.drops_triggers?(serving)
        assert_raises(ActiveRecord::StatementInvalid) { serving.execute("DROP TRIGGER masks_tenant_insert_actors") }
        assert_empty MySQL.unguarded(@connection)
      ensure
        serving&.disconnect!
      end

      test "a serving user that holds TRIGGER through a role counts as able to drop a guard" do
        database = @connection.quote_table_name(@connection.current_database)
        @connection.execute("CREATE USER #{@connection.quote(SERVING)}@'%' IDENTIFIED BY 'serving'")
        DatabaseGrants.grant!(@connection, SERVING)
        @connection.execute("CREATE ROLE #{@connection.quote(ROLE)}")
        @connection.execute("GRANT TRIGGER ON #{database}.* TO #{@connection.quote(ROLE)}")
        @connection.execute("GRANT #{@connection.quote(ROLE)} TO #{@connection.quote(SERVING)}@'%'")
        @connection.execute("SET DEFAULT ROLE #{@connection.quote(ROLE)} TO #{@connection.quote(SERVING)}@'%'")

        serving = @connection.class.new(@connection.pool.db_config.configuration_hash.merge(username: SERVING, password: "serving"))

        assert MySQL.drops_triggers?(serving)
      ensure
        serving&.disconnect!
      end

      test "granting to the user that migrates is refused" do
        refused = assert_raises(DatabaseGrants::Refused) do
          DatabaseGrants.grant!(@connection, @connection.select_value("SELECT CURRENT_USER()"))
        end

        assert_match "MASKS_MIGRATION_USER", refused.message
      end

      test "a server that connects as a user holding TRIGGER refuses to enter a tenant" do
        PretendsToServe.serving = true
        Tenancy.recheck!

        error = assert_raises(MySQL::Exposed) { within { flunk "entered a tenant as a user that can drop the guards" } }

        assert_match "TRIGGER", error.message
      ensure
        PretendsToServe.serving = false
      end

      test "a tenant switch names the tenant on the connection, and leaving it clears the name" do
        assert_equal @tenant.id, within { @connection.select_value("SELECT #{MySQL::TENANT}") }
        assert_nil @connection.select_value("SELECT #{MySQL::TENANT}")
        assert_equal 1, Tenancy.across_tenants { @connection.select_value("SELECT #{MySQL::ACROSS}") }
        assert_equal 0, @connection.select_value("SELECT #{MySQL::ACROSS}")
      end
    end
  end
end
