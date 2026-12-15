module Masks
  module Server
    module Tenancy
      module Migration
        def enable_row_level_security(table)
          return if SQLite.sqlite?(connection)

          execute <<~SQL
            ALTER TABLE #{table} ENABLE ROW LEVEL SECURITY;
            ALTER TABLE #{table} FORCE ROW LEVEL SECURITY;

            CREATE POLICY tenant_isolation ON #{table}
              USING (tenant_id = NULLIF(current_setting('#{SETTING}', true), '')::bigint)
              WITH CHECK (tenant_id = NULLIF(current_setting('#{SETTING}', true), '')::bigint);
          SQL
        end

        def across_tenants(table, &block)
          return Tenancy.across_tenants(&block) if SQLite.sqlite?(connection)

          begin
            execute "ALTER TABLE #{table} NO FORCE ROW LEVEL SECURITY"

            Tenancy.across_tenants(&block)
          ensure
            execute "ALTER TABLE #{table} FORCE ROW LEVEL SECURITY"
          end
        end

        def disable_row_level_security(table)
          return if SQLite.sqlite?(connection)

          execute <<~SQL
            DROP POLICY IF EXISTS tenant_isolation ON #{table};
            ALTER TABLE #{table} NO FORCE ROW LEVEL SECURITY;
            ALTER TABLE #{table} DISABLE ROW LEVEL SECURITY;
          SQL
        end

        def postgres?
          !SQLite.sqlite?(connection)
        end
      end
    end
  end
end
