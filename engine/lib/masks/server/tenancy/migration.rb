module Masks
  module Server
    module Tenancy
      module Migration
        def enable_row_level_security(table)
          return unless postgres?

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
          return across_mysql_tenants(&block) if MySQL.mysql?(connection)

          begin
            execute "ALTER TABLE #{table} NO FORCE ROW LEVEL SECURITY"

            Tenancy.across_tenants(&block)
          ensure
            execute "ALTER TABLE #{table} FORCE ROW LEVEL SECURITY"
          end
        end

        def disable_row_level_security(table)
          return unless postgres?

          execute <<~SQL
            DROP POLICY IF EXISTS tenant_isolation ON #{table};
            ALTER TABLE #{table} NO FORCE ROW LEVEL SECURITY;
            ALTER TABLE #{table} DISABLE ROW LEVEL SECURITY;
          SQL
        end

        def postgres?
          Dialect.of(connection) == :postgres
        end

        private

          def across_mysql_tenants(&block)
            MySQL.enter(connection, nil, across: true)

            Tenancy.across_tenants(&block)
          ensure
            MySQL.enter(connection, Current.tenant&.id)
          end
      end
    end
  end
end
