module Masks
  module Server
    module SQLite
      ADAPTER = "SQLite".freeze
      ALLOWS = "masks_tenant_allows".freeze
      HOLDS_SCOPE = "masks_holds_scope".freeze
      COLUMN = "tenant_id".freeze
      TENANTS = "tenants".freeze
      ACTIONS = { "insert" => %w[NEW], "update" => %w[OLD NEW], "delete" => %w[OLD] }.freeze
      TYPES = { jsonb: { name: "json" }, uuid: { name: "varchar" } }.freeze
      RANDOM_UUID = "gen_random_uuid()".freeze
      UUID = "lower(hex(randomblob(4)) || '-' || hex(randomblob(2)) || '-4' || substr(hex(randomblob(2)), 2) || '-' || " \
             "substr('89ab', 1 + (random() & 3), 1) || substr(hex(randomblob(2)), 2) || '-' || hex(randomblob(6)))".freeze

      class Unguarded < StandardError
        def initialize(tables)
          super(
            "this server keeps its tables in SQLite, and #{tables.join(', ')} #{tables.one? ? 'has' : 'have'} no " \
            "tenant guard. SQLite has no row-level security, so masks guards each table whose tenant_id names a tenant " \
            "with triggers that refuse a write for any tenant but the current one. Run bin/rails db:migrate, " \
            "which puts the guards back."
          )
        end
      end

      class << self
        def sqlite?(connection)
          connection.adapter_name == ADAPTER
        end

        def guarded_tables(connection)
          connection.tables.select do |table|
            connection.foreign_keys(table).any? { |key| key.column == COLUMN && key.to_table == TENANTS }
          end.sort
        end

        def guards?(connection)
          sqlite?(connection) && Tenancy.masks?(connection)
        end

        def guard!(connection)
          return unless guards?(connection)

          stale_triggers(connection).each { |name| connection.execute("DROP TRIGGER #{connection.quote_table_name(name)}") }

          guarded_tables(connection).each do |table|
            ACTIONS.each { |action, rows| connection.execute(trigger(connection, table, action, rows)) }
          end
        end

        def unguarded(connection)
          held = connection.select_values("SELECT name FROM sqlite_master WHERE type = 'trigger'").to_set

          guarded_tables(connection).reject do |table|
            ACTIONS.keys.all? { |action| held.include?(trigger_name(table, action)) }
          end
        end

        def guarded!(connection)
          missing = unguarded(connection)

          raise Unguarded, missing if missing.any?
        end

        def stale_triggers(connection)
          connection.select_rows("SELECT name, tbl_name FROM sqlite_master WHERE type = 'trigger'").filter_map do |name, table|
            name if name.start_with?("masks_tenant_") && ACTIONS.keys.none? { |action| name == trigger_name(table, action) }
          end
        end

        def trigger_name(table, action)
          "masks_tenant_#{action}_#{table}"
        end

        def install
          ActiveSupport.on_load(:active_record_sqlite3adapter) do
            singleton_class.prepend(Types)
            prepend(Connection)
            ActiveRecord::ConnectionAdapters::SQLite3::TableDefinition.prepend(Columns)
          end

          ActiveSupport.on_load(:active_record) do
            ActiveRecord::Migration.prepend(Migrating)
            ActiveRecord::Tasks::DatabaseTasks.singleton_class.prepend(SchemaLoading)
          end
        end

        private

          def trigger(connection, table, action, rows)
            refused = connection.quote("masks: #{table} refuses a #{action} for a tenant other than the current one")
            checks = rows.map { |row| "NOT #{ALLOWS}(#{row}.#{COLUMN})" }.join(" OR ")

            <<~SQL
              CREATE TRIGGER IF NOT EXISTS #{trigger_name(table, action)}
              BEFORE #{action.upcase} ON #{connection.quote_table_name(table)}
              WHEN #{checks}
              BEGIN SELECT RAISE(ABORT, #{refused}); END
            SQL
          end
      end

      module Types
        def native_database_types
          @masks_native_database_types ||= super.merge(TYPES)
        end
      end

      module ColumnTypes
        def jsonb(*names, **options)
          names.each { |name| column(name, :jsonb, **options) }
        end

        def uuid(*names, **options)
          names.each { |name| column(name, :uuid, **options) }
        end
      end

      module Columns
        include ColumnTypes

        def new_column_definition(name, type, **options)
          type = :json if options.delete(:array)

          super
        end
      end

      module Connection
        def quote_default_expression(value, column)
          return "(#{UUID})" if value.is_a?(Proc) && value.call == RANDOM_UUID

          super
        end

        def update_table_definition(...)
          super.extend(ColumnTypes)
        end

        private

          def configure_connection
            super

            @raw_connection.create_function(ALLOWS, 1) do |function, tenant_id|
              function.result = Tenancy.holds?(tenant_id) ? 1 : 0
            end

            @raw_connection.create_function(HOLDS_SCOPE, 3) do |function, scopes, held, standard|
              function.result = Dialect.holds_scope?(scopes, held, standard) ? 1 : 0
            end
          end
      end

      module Migrating
        def exec_migration(connection, direction)
          super
          SQLite.guard!(connection)
        end
      end

      module SchemaLoading
        def load_schema(...)
          super.tap { migration_connection_pool.with_connection { |connection| SQLite.guard!(connection) } }
        end

        def migrate(...)
          super.tap { migration_connection_pool.with_connection { |connection| SQLite.guard!(connection) } }
        end

        def prepare_all(...)
          super.tap do
            each_current_configuration(env) do |db_config|
              with_temporary_pool(db_config) { migration_connection_pool.with_connection { |connection| SQLite.guard!(connection) } }
            end
          end
        end
      end
    end
  end
end
