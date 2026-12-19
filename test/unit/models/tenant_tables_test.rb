module Masks
  module Server
    require "test_helper"

    class TenantTablesTest < ActiveSupport::TestCase
      ROWS = { "insert" => %w[new], "update" => %w[old new], "delete" => %w[old] }.freeze

      test "every table with a tenant_id column is kept to one tenant by the database itself" do
        tables = tables_with_a_tenant

        assert_operator tables.size, :>=, TenantScopedModels.tables.size
        assert_empty TenantScopedModels.tables - tables
        assert_empty open_tables(tables), "the database lets one tenant reach another's rows in these tables"
      end

      test "a table that gains a tenant_id and no guard is found" do
        skip "MySQL commits a transaction before CREATE TABLE" if Dialect.mysql?

        connection.create_table(:unguarded_things) { |table| table.bigint :tenant_id }

        assert_includes tables_with_a_tenant, "unguarded_things"
        assert_equal [ "unguarded_things" ], open_tables(tables_with_a_tenant)
      end

      test "a policy that is enabled and not forced, or joined by a second one, is found" do
        postgres_only!

        connection.execute("ALTER TABLE actors NO FORCE ROW LEVEL SECURITY")
        connection.execute("CREATE POLICY everything ON clients USING (true)")

        assert_equal %w[actors clients], open_tables(tables_with_a_tenant)
      end

      module TenantScopedModels
        def self.tables
          ::Rails.application.eager_load!

          ApplicationRecord.descendants.select { |model| model.include?(TenantScoped) }.map(&:table_name).uniq
        end
      end

      private

        def connection
          ApplicationRecord.connection
        end

        def tables_with_a_tenant
          connection.schema_cache.clear!
          connection.tables.select { |table| connection.columns(table).any? { |column| column.name == "tenant_id" } }.sort
        end

        def open_tables(tables)
          guarded = Dialect.database == :postgres ? policed : triggered(tables)

          tables - guarded
        end

        def policed
          enforced = connection.select_values(<<~SQL)
            SELECT relname FROM pg_class
            WHERE relnamespace = 'public'::regnamespace AND relrowsecurity AND relforcerowsecurity
          SQL

          policies = connection.select_all("SELECT * FROM pg_policies WHERE schemaname = 'public'").group_by { |policy| policy["tablename"] }

          enforced.select { |table| policies.fetch(table, []).then { |held| held.one? && isolates?(held.first) } }
        end

        def isolates?(policy)
          policy["cmd"] == "ALL" && policy["roles"].to_s.include?("public") &&
            policy.values_at("qual", "with_check").all? { |rule| rule.to_s.match?(/\A\(tenant_id = .*current_setting\('#{Regexp.escape(Tenancy::SETTING)}'/) }
        end

        def triggered(tables)
          held = Dialect.mysql? ? mysql_triggers : sqlite_triggers

          tables.select do |table|
            ROWS.all? { |action, rows| held.any? { |trigger| refuses?(trigger, table, action, rows) } }
          end
        end

        def refuses?(trigger, table, action, rows)
          trigger[:table] == table && trigger[:action] == action && trigger[:refuses] &&
            rows.all? { |row| trigger[:body].include?("#{row}.tenant_id") }
        end

        def sqlite_triggers
          connection.select_rows("SELECT tbl_name, sql FROM sqlite_master WHERE type = 'trigger'").map do |table, sql|
            body = sql.downcase

            { table: table, action: body[/before (insert|update|delete) on/, 1], body: body,
              refuses: body.include?("raise(abort") && body.include?("when not masks_tenant_allows") }
          end
        end

        def mysql_triggers
          connection.select_rows(<<~SQL).map do |table, action, timing, statement|
            SELECT EVENT_OBJECT_TABLE, EVENT_MANIPULATION, ACTION_TIMING, ACTION_STATEMENT
            FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE()
          SQL
            body = statement.downcase

            { table: table, action: action.downcase, body: body,
              refuses: timing == "BEFORE" && body.include?("if not (") && body.include?("signal sqlstate '45000'") && body.include?("@masks_tenant_id") }
          end
        end
    end
  end
end
