module Masks
  module Server
    module DatabaseGrants
      class Refused < StandardError; end

      TABLES = "SELECT, INSERT, UPDATE, DELETE".freeze
      SEQUENCES = "USAGE, SELECT, UPDATE".freeze
      MYSQL = "#{TABLES}, EXECUTE".freeze

      class << self
        def grant!(connection, role)
          raise Refused, "MASKS_SERVING_USER names no role to grant to" if role.blank?
          return grant_mysql!(connection, role) if MySQL.mysql?(connection)

          if role == connection.select_value("SELECT current_user")
            raise Refused, "#{role} migrates and serves, so it owns every table and grants would change nothing. " \
                           "Set MASKS_MIGRATION_USER to a role of its own."
          end

          held = connection.quote_column_name(role)

          connection.execute(<<~SQL)
            GRANT USAGE ON SCHEMA public TO #{held};
            GRANT #{TABLES} ON ALL TABLES IN SCHEMA public TO #{held};
            GRANT #{SEQUENCES} ON ALL SEQUENCES IN SCHEMA public TO #{held};
            ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT #{TABLES} ON TABLES TO #{held};
            ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT #{SEQUENCES} ON SEQUENCES TO #{held};
          SQL
        end

        def grant_mysql!(connection, role)
          user, host = role.split("@", 2)
          held = "#{connection.quote(user)}@#{connection.quote(host.presence || '%')}"

          if user == connection.select_value("SELECT SUBSTRING_INDEX(CURRENT_USER(), '@', 1)")
            raise Refused, "#{user} migrates and serves, so it holds TRIGGER and grants would change nothing. " \
                           "Set MASKS_MIGRATION_USER to a user of its own."
          end

          named = connection.quote_table_name(connection.current_database)
          exact = exact_database(connection)

          connection.execute("GRANT #{MYSQL} ON #{exact}.* TO #{held}")
          connection.execute("REVOKE IF EXISTS #{MYSQL} ON #{named}.* FROM #{held}") unless exact == named
        end

        def exact_database(connection)
          name = connection.current_database
          literal = connection.select_value("SELECT @@GLOBAL.partial_revokes").to_i == 1

          connection.quote_table_name(literal ? name : name.gsub(/[\\_%]/) { |wildcard| "\\#{wildcard}" })
        end

        def grant_everywhere!(role)
          configurations.each do |config|
            next puts("masks: #{config.database} is SQLite, which has no roles to grant to") if config.adapter.to_s.start_with?("sqlite")

            ActiveRecord::Base.establish_connection(config)
            grant!(ActiveRecord::Base.connection, role)
            puts "masks: #{role} holds #{MySQL.mysql?(ActiveRecord::Base.connection) ? MYSQL : TABLES} on #{config.database}"
          end
        ensure
          ActiveRecord::Base.establish_connection
        end

        def configurations
          all = ActiveRecord::Base.configurations.configs_for(env_name: ::Rails.env)

          Server.engine? ? all.select { |config| config.name == Server.config.database.to_s } : all
        end
      end
    end
  end
end
