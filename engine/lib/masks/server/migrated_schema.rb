module Masks
  module Server
    module MigratedSchema
      class << self
        def install
          ActiveSupport.on_load(:active_record) do
            ActiveRecord::Tasks::DatabaseTasks.singleton_class.prepend(Loading)
          end
        end

        def covers?(db_config)
          database = Server.config.database

          database.present? && db_config.name == database.to_s && db_config.schema_dump.nil?
        end

        def migrate(pool)
          held = ActiveRecord::Migration.verbose
          ActiveRecord::Migration.verbose = false

          pool.migration_context.migrate
          pool.schema_cache.clear!
        ensure
          ActiveRecord::Migration.verbose = held
        end
      end

      module Loading
        def load_schema(db_config, format = db_config.schema_format, file = nil)
          return super if file || !MigratedSchema.covers?(db_config)

          MigratedSchema.migrate(migration_connection_pool)
        end

        def schema_up_to_date?(configuration, format = nil, file = nil)
          db_config = resolve_configuration(configuration)

          return super if file || !MigratedSchema.covers?(db_config)

          with_temporary_pool(db_config) { |pool| pool.migration_context.pending_migration_versions.empty? }
        rescue ActiveRecord::NoDatabaseError
          false
        end
      end
    end
  end
end
