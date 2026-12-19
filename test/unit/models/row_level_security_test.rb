module Masks
  module Server
    require "test_helper"

    module PretendsToBypass
      mattr_accessor :pretending, default: false
      mattr_accessor :owning, default: false
      mattr_accessor :guarding, default: nil

      def role_privileges
        return { "rolname" => "postgres", "bypasses" => true } if PretendsToBypass.pretending
        return { "rolname" => "masks", "bypasses" => false, "owns" => true } if PretendsToBypass.owning

        super
      end

      def guards_ownership?
        PretendsToBypass.guarding.nil? ? super : PretendsToBypass.guarding
      end
    end

    Tenancy.singleton_class.prepend(PretendsToBypass)

    class RowLevelSecurityTest < ActiveSupport::TestCase
      setup do
        postgres_only!

        ::Rails.application.eager_load!

        @tables = ApplicationRecord.descendants
          .select { |model| model.include?(TenantScoped) }
          .map(&:table_name)
          .uniq
      end

      test "there is at least one tenant-scoped table to protect" do
        assert_not_empty @tables
      end

      test "every tenant-scoped table carries an isolation policy" do
        policed = connection.select_values(<<~SQL)
          SELECT tablename FROM pg_policies WHERE policyname = 'tenant_isolation'
        SQL

        assert_empty @tables - policed,
                     "these tables have no tenant_isolation policy in this database, so the only " \
                     "thing separating tenants is the default scope in Ruby"
      end

      test "every tenant-scoped table forces row-level security on its owner" do
        forced = connection.select_values(<<~SQL)
          SELECT relname FROM pg_class WHERE relrowsecurity AND relforcerowsecurity
        SQL

        assert_empty @tables - forced,
                     "row-level security that is not FORCEd does not apply to the table owner, " \
                     "which is the role the application connects as"
      end

      test "every table carrying a tenant_id carries an isolation policy too" do
        policed = connection.select_values(<<~SQL)
          SELECT tablename FROM pg_policies WHERE policyname = 'tenant_isolation'
        SQL

        assert_empty carrying - policed,
                     "a migration gave these tables a tenant_id and never called " \
                     "enable_row_level_security, so the database will hand one tenant another's rows"
      end

      test "every table carrying a tenant_id has a model that scopes itself to one" do
        unscoped = carrying.reject do |table|
          models = ApplicationRecord.descendants.select { |model| model.table_name == table }

          models.any? && models.all? { |model| model.include?(TenantScoped) }
        end

        assert_empty unscoped,
                     "these tables are tenant data the application reads without TenantScoped, so " \
                     "every query against them depends on row-level security alone"
      end

      test "the application does not connect as a role that bypasses row-level security" do
        bypasses = connection.select_value(<<~SQL)
          SELECT rolbypassrls OR rolsuper FROM pg_roles WHERE rolname = current_user
        SQL

        assert_not bypasses,
                   "the application role can see through row-level security, which makes every " \
                   "policy above decorative"
      end

      test "a role that bypasses row-level security is refused before a switch, not after" do
        forget_isolation
        PretendsToBypass.pretending = true

        refused = assert_raises(Tenancy::Exposed) do
          Tenancy.switch(@tenant) { flunk "the switch went through on a role that sees every tenant" }
        end

        assert_match "postgres", refused.message
      ensure
        PretendsToBypass.pretending = false
        forget_isolation
      end

      test "a role that owns the protected tables is refused in production" do
        forget_isolation
        PretendsToBypass.owning = true
        PretendsToBypass.guarding = true

        refused = assert_raises(Tenancy::Owner) do
          Tenancy.switch(@tenant) { flunk "the switch went through on a role that can turn the policies off" }
        end

        assert_match "MASKS_MIGRATION_USER", refused.message
      ensure
        PretendsToBypass.owning = false
        PretendsToBypass.guarding = nil
        forget_isolation
      end

      test "a role that owns the protected tables is allowed where one role migrates and serves" do
        forget_isolation
        PretendsToBypass.owning = true
        PretendsToBypass.guarding = false

        assert_equal @tenant.id, Tenancy.switch(@tenant) { Current.tenant.id }
      ensure
        PretendsToBypass.owning = false
        PretendsToBypass.guarding = nil
        forget_isolation
      end

      test "ownership goes unguarded in development and test, where one role migrates and serves" do
        assert_not Tenancy.guards_ownership?
      end

      test "ownership is guarded on a deployed server, and not in engine mode" do
        mode = Server.config.mode

        deployed do
          Server.config.mode = :server
          assert Tenancy.guards_ownership?

          Server.config.mode = :engine
          assert_not Tenancy.guards_ownership?
        end
      ensure
        Server.config.mode = mode
      end

      test "the role privileges report whether this role owns a protected table" do
        held = Tenancy.role_privileges

        assert_includes held.keys, "owns"
        assert held["owns"], "the suite migrates and serves as one role, so it owns them"
      end

      private

        def forget_isolation
          Tenancy.recheck!
        end

        def carrying
          @carrying ||= connection.select_values(<<~SQL)
            SELECT table_name FROM information_schema.columns
            WHERE table_schema = 'public' AND column_name = 'tenant_id'
          SQL
        end

        def connection
          ActiveRecord::Base.connection
        end
    end
  end
end
