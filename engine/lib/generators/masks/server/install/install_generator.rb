require "rails/generators/base"

module Masks
  module Server
    module Generators
      class InstallGenerator < ::Rails::Generators::Base
        source_root File.expand_path("templates", __dir__)

        desc "Mount the masks provider in this app, write its initializer, and say what the database needs."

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

        def create_initializer
          template "masks_server.rb.tt", "config/initializers/masks_server.rb"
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
            insert_into_file "config/recurring.yml", "#{Recurring::INCLUDE}\n", after: /^#{key}:[^\n]*\n/, force: true
          end
        end

        def serve_ldap
          path = File.join(destination_root, "config/puma.rb")

          return unless File.exist?(path) && !File.read(path).include?("masks_ldap")

          append_to_file "config/puma.rb", "\nplugin :masks_ldap\n"
        end

        def say_what_is_left
          say ""
          say "masks is mounted #{where}.", :green
          say ""

          engine? ? say_engine_database : say_server_database
          say_cache_store if engine?

          say "config/recurring.yml schedules masks' maintenance jobs on the maintenance queue."
          say "Run a Solid Queue worker that serves it."
          say ""
          say "In production, masks keeps the address its setup screen was first opened at, and builds the"
          say "issuer and every emailed link from it. To name the address yourself, set"
          say "MASKS_PUBLIC_ORIGIN_TEMPLATE to #{origin_example}."
          say ""
          say "Then run bin/rails db:prepare and bin/rails masks:tenants, and open #{login_path} to set up"
          say "the first account with the setup token masks prints."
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

          def say_engine_database
            say "Add a database of its own for masks to config/database.yml, in each environment:"
            say ""
            say "  #{options[:database]}:"
            say "    <<: *default"
            say "    database: #{File.basename(destination_root)}_#{options[:database]}_<%= Rails.env %>"
            say "    username: masks"
            say "    migrations_paths: <%= Masks::Server::Engine.root.join(\"db/migrate\") %>"
            say "    schema_dump: false"
            say ""
            say "Its role must hold neither SUPERUSER nor BYPASSRLS, or masks refuses every request that needs"
            say "a tenant: row-level security is what keeps one tenant's accounts and keys away from another's."
            say ""
            say "Controllers that need the signed-in account include Masks::Server::Host, which gives them"
            say "masks_actor and require_masks_actor!." unless subdomain?
            say "On a subdomain, sign this app in with the masks-client gem's Masks::Rails, as any other client." if subdomain?
            say ""
          end

          def say_cache_store
            say "masks holds one-time sign-in state, rate limits, and health findings in Rails.cache, so"
            say "every process that serves it must share one cache store, such as :solid_cache_store,"
            say ":redis_cache_store or :mem_cache_store. In production, masks refuses to boot on"
            say ":memory_store or :null_store."

            if Configuration.unshared_cache_store?(cache_store)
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
end
