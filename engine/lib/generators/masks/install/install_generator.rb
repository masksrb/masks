require "rails/generators/base"
require_relative "database_yml"

module Masks
  module Generators
    class InstallGenerator < ::Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      desc "Mount masks in this app, give it a database, and create its tenant."

      class_option :mode, type: :string, default: "engine", enum: %w[engine server],
                   desc: "engine mounts masks inside this app; server makes this app masks and nothing else"
      class_option :at, type: :string, default: "/auth",
                   desc: "The path to mount masks at, in engine mode"
      class_option :host, type: :string, default: nil,
                   desc: "A subdomain to serve masks on instead of a path, in engine mode"
      class_option :database, type: :string, default: "masks",
                   desc: "The database.yml entry masks keeps its tables in, in engine mode"
      class_option :tenant, type: :string, default: "app",
                   desc: "The tenant this app's accounts belong to, in engine mode"
      class_option :database_tasks, type: :boolean, default: true,
                   desc: "Prepare the masks database and create the tenant once the files are written"
      class_option :ldap, type: :boolean, default: false,
                   desc: "Add plugin :masks_ldap to config/puma.rb, so Puma also serves LDAP"

      def create_initializer
        template "masks.rb.tt", "config/initializers/masks.rb"
      end

      def mount_engine
        route mount_line
      end

      def schedule_jobs
        path = File.join(destination_root, "config/recurring.yml")
        held = File.exist?(path) ? File.read(path) : ""

        return if held.include?("Masks::Server::Recurring.")

        keys = held.scan(/^(\w+):/).flatten

        return template("recurring.yml.tt", "config/recurring.yml", force: true) if keys.empty?

        (keys.include?("default") ? [ "default" ] : keys).each do |key|
          insert_into_file "config/recurring.yml", "#{Server::Recurring::INCLUDE}\n", after: /^#{key}:[^\n]*\n/, force: true
        end
      end

      def serve_ldap
        return unless options[:ldap]

        path = File.join(destination_root, "config/puma.rb")
        return say("config/puma.rb is missing, so plugin :masks_ldap was not added.", :yellow) unless File.exist?(path)
        return if File.read(path).include?("masks_ldap")

        append_to_file "config/puma.rb", "\nplugin :masks_ldap\n"
      end

      def configure_database
        return unless engine?

        path = File.join(destination_root, "config/database.yml")

        return @database = :missing unless File.exist?(path)

        held = File.read(path)

        return @database = :sqlite if DatabaseYml.sqlite?(held)

        yml = DatabaseYml.new(held, entry: options[:database], prefix: app_prefix)

        return @database = :present if yml.changed.empty? && yml.present.any?
        return @database = :unread if yml.changed.empty?

        create_file "config/database.yml", yml.to_s, force: true
        @database = :written
      end

      def prepare_database
        return unless engine? && options[:database_tasks] && %i[written present].include?(@database) && !options[:pretend]

        return @database = :exposed if exposed_role?

        @prepared = rails_command("db:prepare") && rails_command("masks:tenants")
      end

      def say_what_is_left
        say ""
        say "masks is mounted #{where}.", :green
        say ""

        engine? ? say_engine_database : say_server_database
        say_cache_store if engine?

        say "Register the clients your app expects in db/seeds.rb with Masks.seed." if engine?
        say "" if engine?
        say "config/recurring.yml schedules masks' maintenance jobs on the maintenance queue."
        say "Run a Solid Queue worker that serves it."
        say ""
        say "In production, masks keeps the address its setup screen was first opened at, and builds the"
        say "issuer and every emailed link from it. To name the address yourself, set"
        say "MASKS_PUBLIC_ORIGIN_TEMPLATE to #{origin_example}."
        say ""

        if @prepared
          say "Open #{login_path} and set up the first account with the setup token printed above.", :green
        else
          say "Then run bin/rails db:prepare and bin/rails masks:tenants, and open #{login_path} to set up"
          say "the first account with the setup token masks prints."
        end

        say ""
      end

      private

        def engine?
          options[:mode] == "engine"
        end

        def subdomain?
          engine? && options[:host].present?
        end

        def mount_path
          engine? && !subdomain? ? options[:at] : "/"
        end

        def mount_line
          mount = %(mount Masks::Server::Engine, at: "#{mount_path}")

          subdomain? ? %(constraints(host: "#{options[:host]}") { #{mount} }) : mount
        end

        def where
          return "at the root of #{options[:host]}" if subdomain?

          "at #{mount_path}"
        end

        def login_path
          mount_path == "/" ? "/login" : "#{mount_path}/login"
        end

        def origin_example
          return "https://#{options[:host]}" if subdomain?
          return "https://auth.example.com" unless engine?

          "https://app.example.com#{options[:at]}"
        end

        def app_prefix
          application = ::Rails.application if defined?(::Rails.application)

          application ? application.class.module_parent_name.underscore : File.basename(destination_root)
        end

        def exposed_role?
          return false unless defined?(::ActiveRecord::Base) && defined?(::Rails.application) && ::Rails.application

          ::ActiveRecord::Base.with_connection do |connection|
            connection.select_value("SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user") == true
          end
        rescue StandardError
          false
        end

        def say_engine_database
          case @database
          when :written
            say "config/database.yml gained a #{options[:database]} entry in each environment, merged from that"
            say "environment's primary database. masks keeps its tables there."
          when :present
            say "config/database.yml already names a #{options[:database]} database. masks keeps its tables there."
          when :sqlite
            say "This app's database.yml uses SQLite. masks needs Postgres, whose row-level security keeps", :yellow
            say "one tenant's accounts and keys away from another's. Switch the app to Postgres, then run", :yellow
            say "this generator again.", :yellow
          when :exposed
            say "This app connects to Postgres as a role holding SUPERUSER or BYPASSRLS, which sees through", :yellow
            say "row-level security, so masks refuses every request that needs a tenant. Create a role without", :yellow
            say "either, give it the app's databases, and name it in config/database.yml.", :yellow
          else
            say "config/database.yml has no environment the generator can read, so it left the file alone.", :yellow if @database == :unread
            say "Add a database of its own for masks to config/database.yml, in each environment:"
            say ""
            say "  #{options[:database]}:"
            say "    <<: *primary_development"
            say "    database: #{app_prefix}_development_#{options[:database]}"
            say "    migrations_paths: #{DatabaseYml::MIGRATIONS}"
            say "    schema_dump: false"
            say ""
            say "Its role must hold neither SUPERUSER nor BYPASSRLS, or masks refuses every request that needs"
            say "a tenant: row-level security is what keeps one tenant's accounts and keys away from another's."
          end

          say ""
          say "Controllers that need the signed-in account include Masks::Controller. mask names the"
          say "actions that need one, and masks_actor is the person who signed in." unless subdomain?
          say "On a subdomain, sign this app in with the masks-client gem's Masks::Rails, as any other client." if subdomain?
          say ""
        end

        def say_cache_store
          say "masks holds one-time sign-in state, rate limits, and health findings in Rails.cache, so"
          say "every process that serves it must share one cache store, such as :solid_cache_store,"
          say ":redis_cache_store or :mem_cache_store. In production, masks refuses to boot on"
          say ":memory_store or :null_store."

          if Server::Configuration.unshared_cache_store?(cache_store)
            say ""
            say "This app's cache_store is #{Array(cache_store).first.inspect}. Change it before you deploy.", :yellow
          end

          say ""
        end

        def cache_store
          ::Rails.application&.config&.cache_store if defined?(::Rails.application)
        end

        def say_server_database
          say "masks keeps its tables in the primary database. Connect as a role holding neither"
          say "SUPERUSER nor BYPASSRLS, and set config.active_record.schema_format = :sql, since"
          say "row-level security does not survive a schema.rb."
          say ""
        end
    end
  end
end
