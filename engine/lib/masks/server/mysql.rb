module Masks
  module Server
    module MySQL
      ADAPTERS = %w[Mysql2 Trilogy].freeze
      TENANT = "@masks_tenant_id".freeze
      ACROSS = "@masks_across_tenants".freeze
      POOL_PROBE = "@masks_pool_probe".freeze
      TRIGGERS = "masks_triggers".freeze
      LISTING = "RETURN (SELECT COALESCE(JSON_ARRAYAGG(JSON_ARRAY(TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_STATEMENT)), " \
                "JSON_ARRAY()) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE())".freeze
      COLUMN = "tenant_id".freeze
      TENANTS = "tenants".freeze
      ACTIONS = { "insert" => %w[NEW], "update" => %w[OLD NEW], "delete" => %w[OLD] }.freeze
      TYPES = { jsonb: { name: "json" }, uuid: { name: "varchar", limit: 36 } }.freeze
      CHARSET = "utf8mb4".freeze
      COLLATION = "utf8mb4_bin".freeze
      RANDOM_UUID = "gen_random_uuid()".freeze
      UUID = "lower(concat(hex(random_bytes(4)), '-', hex(random_bytes(2)), '-4', substr(hex(random_bytes(2)), 2), '-', " \
             "substr('89ab', 1 + (ascii(random_bytes(1)) & 3), 1), substr(hex(random_bytes(2)), 2), '-', hex(random_bytes(6))))".freeze
      EXPRESSION_DEFAULT = /\A(?:text|tinytext|mediumtext|longtext|blob|tinyblob|mediumblob|longblob|json)\b/
      NOT_NULL = /\A`?(\w+)`? IS NOT NULL\z/i
      UNCAPPED = 255
      PROBE = "masks_trigger_probe".freeze
      LITERAL_DEFAULT = /\A(?:cast\()?(?:_\w+)?'((?:[^'\\]|\\.|'')*)'(?: as json\))?\z/m

      class Unguarded < StandardError
        def initialize(tables)
          super(
            "this server keeps its tables in MySQL, and #{tables.join(', ')} #{tables.one? ? 'has' : 'have'} no " \
            "tenant guard. MySQL has no row-level security, so masks guards each table whose tenant_id names a tenant " \
            "with triggers that refuse a write for any tenant but the current one. Run bin/rails db:migrate, " \
            "which puts the guards back."
          )
        end
      end

      class Exposed < StandardError
        def initialize(user)
          super(
            "this server connects to MySQL as #{user}, which holds the TRIGGER privilege. A user holding it can drop " \
            "the triggers that keep one tenant's rows away from another's, so a single SQL injection would write to " \
            "every tenant. Migrate as a separate user named by MASKS_MIGRATION_USER and MASKS_MIGRATION_PASSWORD, " \
            "and serve as a user that holds only the grants bin/rails masks:grants hands it."
          )
        end
      end

      class << self
        def mysql?(connection)
          ADAPTERS.include?(connection.adapter_name)
        end

        def guards?(connection)
          mysql?(connection) && Tenancy.masks?(connection)
        end

        def guarded_tables(connection)
          connection.select_values(<<~SQL).uniq.sort
            SELECT TABLE_NAME FROM information_schema.KEY_COLUMN_USAGE
            WHERE TABLE_SCHEMA = DATABASE() AND COLUMN_NAME = #{connection.quote(COLUMN)}
              AND REFERENCED_TABLE_NAME = #{connection.quote(TENANTS)}
          SQL
        end

        def triggers(connection)
          listed = fresh(connection) { connection.select_value("SELECT #{TRIGGERS}()") }

          JSON.parse(listed.to_s).to_h { |name, table, body| [ name, [ table, body ] ] }
        rescue ActiveRecord::StatementInvalid
          {}
        end

        def guard!(connection)
          return unless guards?(connection)

          list!(connection)
          held = triggers(connection)

          held.each do |name, (table, body)|
            next unless name.start_with?("masks_tenant_")
            next if ACTIONS.any? { |action, rows| name == trigger_name(table, action) && body.strip == body(connection, table, action, rows) }

            connection.execute("DROP TRIGGER #{connection.quote_table_name(name)}")
            held.delete(name)
          end

          guarded_tables(connection).each do |table|
            ACTIONS.each do |action, rows|
              next if held.key?(trigger_name(table, action))

              connection.execute(trigger(connection, table, action, rows))
            end
          end
        end

        def prepare!(connection)
          return unless guards?(connection)

          list!(connection)
          probe!(connection) unless connection.table_exists?(TENANTS)
        end

        def narrow_columns(connection)
          [ TENANTS, *guarded_tables(connection) ].uniq.to_h do |table|
            indexed = connection.indexes(table).flat_map { |index| Array(index.columns) }.join(" ").scan(/\w+/)
            narrow = connection.columns(table).select { |column| column.type == :string && column.limit == UNCAPPED }

            [ table, narrow.map(&:name) - indexed ]
          end.reject { |_, names| names.empty? }
        end

        def unguarded(connection)
          held = triggers(connection)

          guarded_tables(connection).reject do |table|
            ACTIONS.all? do |action, rows|
              table_held, body = held[trigger_name(table, action)]
              table_held == table && body.to_s.strip == body(connection, table, action, rows)
            end
          end
        end

        def guarded!(connection)
          missing = unguarded(connection)

          raise Unguarded, missing if missing.any?
        end

        def drops_triggers?(connection)
          held = triggers(connection)

          guarded_tables(connection).any? do |table|
            name = trigger_name(table, "insert")
            next false unless held.key?(name)

            fresh(connection) { connection.select_all("SHOW CREATE TRIGGER #{connection.quote_table_name(name)}") }
            true
          rescue ActiveRecord::StatementInvalid
            false
          end
        end

        def current_user(connection)
          connection.select_value("SELECT CURRENT_USER()")
        end

        def enter(connection, tenant_id, across: Tenancy.across?)
          connection.masks_enter(tenant_id, across)
        end

        def trigger_name(table, action)
          "masks_tenant_#{action}_#{table}"
        end

        def body(connection, table, action, rows)
          refused = connection.quote("masks: #{table} refuses a #{action} for a tenant other than the current one")
          allowed = rows.map { |row| "COALESCE(#{row}.#{COLUMN} = #{TENANT}, FALSE)" }.join(" AND ")

          "BEGIN IF NOT (COALESCE(#{ACROSS} = 1, FALSE) OR (#{allowed})) THEN " \
            "SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = #{refused}; END IF; END"
        end

        def literal_default(default)
          held = default.to_s.gsub(/\\(.)/m, '\1')[LITERAL_DEFAULT, 1]

          held&.gsub(/\\(.)|''/m) { ::Regexp.last_match(1) || "'" }
        end

        def install
          %i[active_record_mysql2adapter active_record_trilogyadapter].each do |hook|
            ActiveSupport.on_load(hook) do
              singleton_class.prepend(Types)
              prepend(Connection)
              set_callback :checkout, :after, -> { Tenancy.adopt(self) }
            end
          end

          ActiveSupport.on_load(:active_record) do
            require "active_record/connection_adapters/abstract_mysql_adapter"

            definition = ActiveRecord::ConnectionAdapters::MySQL::TableDefinition
            definition.prepend(Columns) unless definition < Columns
            ActiveRecord::Migration.prepend(Migrating)
            ActiveRecord::Tasks::DatabaseTasks.singleton_class.prepend(SchemaLoading)
          end
        end

        private

          def fresh(connection, &block)
            return yield unless connection.pool.respond_to?(:disable_query_cache)

            connection.uncached(&block)
          end

          def list!(connection)
            written = connection.select_value(<<~SQL)
              SELECT ROUTINE_DEFINITION FROM information_schema.ROUTINES
              WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = #{connection.quote(TRIGGERS)}
            SQL

            return if written.to_s.strip == LISTING

            connection.execute("DROP FUNCTION IF EXISTS #{TRIGGERS}")
            connection.execute("CREATE FUNCTION #{TRIGGERS}() RETURNS JSON READS SQL DATA SQL SECURITY DEFINER #{LISTING}")
          end

          def probe!(connection)
            connection.execute("CREATE TABLE #{PROBE} (#{COLUMN} bigint)")
            connection.execute("CREATE TRIGGER #{PROBE} BEFORE INSERT ON #{PROBE} FOR EACH ROW BEGIN END")
          ensure
            connection.execute("DROP TABLE IF EXISTS #{PROBE}")
          end

          def trigger(connection, table, action, rows)
            "CREATE TRIGGER #{connection.quote_table_name(trigger_name(table, action))} " \
              "BEFORE #{action.upcase} ON #{connection.quote_table_name(table)} FOR EACH ROW " \
              "#{body(connection, table, action, rows)}"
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
          type = :json if MySQL.guards?(@conn) && options.delete(:array)

          super
        end
      end

      module Connection
        def create_table(table_name, **options, &block)
          if MySQL.guards?(self)
            options[:charset] ||= CHARSET
            options[:collation] ||= COLLATION
          end

          super
        end

        def add_column(table_name, column_name, type, **options)
          type = :json if MySQL.guards?(self) && options.delete(:array)

          super
        end

        def quote_default_expression(value, column)
          return super unless MySQL.guards?(self)
          return "(#{UUID})" if value.is_a?(Proc) && value.call == RANDOM_UUID
          return super unless !value.nil? && !value.is_a?(Proc) && column.respond_to?(:sql_type) && column.sql_type.to_s.match?(EXPRESSION_DEFAULT)

          quoted = super
          column.sql_type.to_s.start_with?("json") ? "(CAST(#{quoted} AS JSON))" : "(#{quoted})"
        end

        def add_index_options(table_name, column_name, **options)
          return super unless options[:where] && MySQL.guards?(self)

          where = options.delete(:where).gsub(/"(\w+)"/) { quote_column_name(::Regexp.last_match(1)) }

          columns = Array(column_name).map(&:to_s)

          return super if !options[:unique] || columns.include?(where[NOT_NULL, 1])

          options[:name] ||= index_name(table_name, columns)
          expression = columns.map { |column| "(CASE WHEN #{where} THEN #{quote_column_name(column)} END)" }.join(", ")

          super(table_name, expression, **options)
        end

        def update_table_definition(...)
          super.extend(ColumnTypes)
        end

        def masks_enter(tenant_id, across)
          internal_execute("SET #{TENANT} = #{tenant_id.nil? ? 'NULL' : Integer(tenant_id)}, #{ACROSS} = #{across ? 1 : 0}",
                           "TENANT", materialize_transactions: false)
        end

        private

          def new_column_from_field(table_name, field, definitions)
            return super unless MySQL.guards?(self)

            literal = MySQL.literal_default(field["Default"]) if field["Extra"].to_s.include?("DEFAULT_GENERATED")
            return super if literal.nil?

            super(table_name, field.merge("Default" => literal, "Extra" => field["Extra"].sub("DEFAULT_GENERATED", "").strip), definitions)
          end

          def configure_connection
            super

            masks_enter(Current.tenant&.id, Tenancy.across?) if MySQL.guards?(self)
          end
      end

      module Migrating
        def exec_migration(connection, direction)
          MySQL.prepare!(connection)
          super
          MySQL.guard!(connection)
        end
      end

      module SchemaLoading
        def load_schema(...)
          super.tap { migration_connection_pool.with_connection { |connection| MySQL.guard!(connection) } }
        end

        def migrate(...)
          super.tap { migration_connection_pool.with_connection { |connection| MySQL.guard!(connection) } }
        end

        def prepare_all(...)
          super.tap do
            each_current_configuration(env) do |db_config|
              with_temporary_pool(db_config) { migration_connection_pool.with_connection { |connection| MySQL.guard!(connection) } }
            end
          end
        end
      end
    end
  end
end
