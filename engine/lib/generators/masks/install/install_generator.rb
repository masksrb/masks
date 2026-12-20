require "rails/generators/base"
require "rotp"
require_relative "database_yml"

module Masks
  module Generators
    class InstallGenerator < ::Rails::Generators::Base
      BUILD_PACKAGES = /\bapt-get install\b[^\n]*\bbuild-essential\b/
      PRODUCTION_CACHE_STORE = /^\s*config\.cache_store\s*=\s*\[?\s*:(\w+)/

      CLIENT_MOUNT = /^ {2}mount Masks::Rails::Engine,? *(?:at:|=>) *["']([^"']+)["']/

      SEED_BLOCK = /^Masks\.seed do\n(?<body>.*?)^end$\n?/m

      source_root File.expand_path("templates", __dir__)

      def self.exit_on_failure? = true

      desc "Mount masks in this app, give it a database, and seed its tenant and first manager."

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
      class_option :manager, type: :string, default: nil,
                   desc: "Serve /manage, and seed this email as its first manager from db/seeds.rb"
      class_option :database_tasks, type: :boolean, default: true,
                   desc: "Prepare and seed the masks database once the files are written"
      class_option :ldap, type: :boolean, default: false,
                   desc: "Add plugin :masks_ldap to config/puma.rb, so Puma also serves LDAP"

      def check_mount
        return if behavior == :revoke || !engine? || subdomain?

        path = File.join(destination_root, "config/routes.rb")
        taken = File.exist?(path) && File.read(path).scan(CLIENT_MOUNT).flatten.any? { |at| at.chomp("/") == mount_path.chomp("/") }
        return unless taken

        raise Thor::Error, "config/routes.rb already mounts Masks::Rails::Engine at #{mount_path}. Nothing was changed. " \
                           "Run the generator again with --at and another path, such as --at /id."
      end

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

      def install_openssl_headers
        path = File.join(destination_root, "Dockerfile")
        return unless File.exist?(path)

        held = File.read(path)
        return if held.include?("libssl-dev") || !held.match?(BUILD_PACKAGES)

        gsub_file "Dockerfile", BUILD_PACKAGES, '\\0 libssl-dev'
      end

      def configure_database
        return unless engine?

        path = File.join(destination_root, "config/database.yml")

        return @database = :missing unless File.exist?(path)

        held = File.read(path)

        yml = DatabaseYml.new(held, entry: options[:database], prefix: app_prefix)

        return @database = :present if yml.changed.empty? && yml.present.any?
        return @database = :unread if yml.changed.empty?

        create_file "config/database.yml", yml.to_s, force: true
        @database = :written
      end

      def seed_accounts
        return unless engine?

        path = File.join(destination_root, "db/seeds.rb")
        held = File.exist?(path) ? File.read(path) : ""

        return if held.include?("Masks.seed") && (!manager? || held.include?("manager #{manager_literal}"))

        block = manager? ? "Masks.seed do\n#{manager_seed}end\n" : actor_seed

        if (seed = held.match(SEED_BLOCK))
          create_file("db/seeds.rb", "#{seed.pre_match}Masks.seed do\n#{seed[:body]}\n#{manager_seed}end\n#{seed.post_match}", force: true)
        elsif held.empty?
          create_file("db/seeds.rb", block)
        else
          append_to_file("db/seeds.rb", "\n#{block}")
        end
      end

      def include_testing
        return unless engine?

        path = File.join(destination_root, "test/test_helper.rb")
        return unless File.exist?(path)

        held = File.read(path)
        return if held.include?("Masks::Testing") || held !~ /^(\s*)class TestCase\b[^\n]*\n/

        indent = Regexp.last_match(1)
        @testing = true
        insert_into_file "test/test_helper.rb", "#{indent}  include Masks::Testing\n", after: /^\s*class TestCase\b[^\n]*\n/
      end

      def prepare_database
        return unless engine? && options[:database_tasks] && %i[written present].include?(@database) && !options[:pretend]

        return @database = :exposed if exposed_role?

        @prepared = rails_command("db:prepare") && rails_command("db:seed")
      end

      def say_what_is_left
        say ""
        say "masks is mounted #{where}.", :green
        say ""

        engine? ? say_engine_database : say_server_database
        say_cache_store if engine?

        if manager?
          say "db/seeds.rb seeds the first manager, #{manager_literal}. In development they sign in with the"
          say "password #{development_password} and a code from the authenticator secret in that file: add it to"
          say "an authenticator app, or run bin/rails runner 'puts ROTP::TOTP.new(secret).now'. In production,"
          say "set MASKS_MANAGER_PASSWORD and MASKS_MANAGER_OTP_SECRET before the first deploy. Without them,"
          say "the seed prints an invitation link, and the first sign-in adds an authenticator app."
          say ""
        elsif engine?
          say "masks serves no #{mount_path == '/' ? '' : mount_path}/manage: config.masks.manage is false, and db/seeds.rb runs the tenant."
          say "Signup is open there, and in development #{actor_nickname} signs in with the password #{development_password}."
          say "Run the generator again with --manager EMAIL to serve /manage and seed its first manager."
          say ""
        end

        if engine?
          say "Add the clients your app expects to the same Masks.seed block, and bin/rails db:seed brings any"
          say "database to that state."
          say ""
        end

        if @testing
          say "test/test_helper.rb includes Masks::Testing. In a test, sign_in \"ada\" signs an actor in for every"
          say "request, and sign_out signs them out."
          say ""
        end
        say "config/recurring.yml schedules masks' maintenance jobs on the maintenance queue."
        say "Run a Solid Queue worker that serves it."
        say ""
        say_public_origin

        who = manager? ? manager_literal : actor_nickname

        if !engine?
          say_server_setup
        elsif @prepared
          say "Sign in at #{login_path} as #{who} with the password #{development_password}.", :green
        else
          say "Then run bin/rails db:prepare and bin/rails db:seed, and sign in at #{login_path} as #{who}"
          say "with the password #{development_password}."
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

        def manager_literal
          options[:manager].to_s.inspect
        end

        def development_password
          "#{app_prefix}-development"
        end

        def manager?
          engine? && options[:manager].present?
        end

        def manager_seed
          "  manager #{manager_literal},\n" \
            "          password: Rails.env.development? ? #{development_password.inspect} : ENV[\"MASKS_MANAGER_PASSWORD\"],\n" \
            "          otp_secret: Rails.env.development? ? #{ROTP::Base32.random.inspect} : ENV[\"MASKS_MANAGER_OTP_SECRET\"]\n"
        end

        def actor_seed
          "Masks.seed do\n  settings name: #{app_prefix.humanize.inspect}\n  policy signup: true\n\n" \
            "  actor #{actor_nickname.inspect}, email: #{actor_email.inspect}, password: #{development_password.inspect} " \
            "if Rails.env.development?\nend\n"
        end

        def actor_email
          options[:manager].presence || git_email || "dev@example.com"
        end

        def actor_nickname
          actor_email.split("@").first.downcase.gsub(/[^a-z0-9._-]/, "").sub(/\A[._-]+/, "").presence || "dev"
        end

        def git_email
          IO.popen(%w[git config user.email], err: File::NULL, &:read).to_s.strip.presence
        rescue SystemCallError
          nil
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

          config = masks_database_config
          return false unless config&.adapter == "postgresql"

          connection = ::ActiveRecord::ConnectionAdapters::PostgreSQLAdapter.new(config.configuration_hash.merge(database: "postgres"))
          connection.select_value("SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user") == true
        rescue StandardError
          false
        ensure
          connection&.disconnect!
        end

        def masks_database_config
          held = ::ActiveRecord::Base.configurations
          held.configs_for(env_name: ::Rails.env, name: options[:database]) || held.configs_for(env_name: ::Rails.env).first
        end

        def say_engine_database
          case @database
          when :written
            say "config/database.yml gained a #{options[:database]} entry in each environment, merged from that"
            say "environment's primary database. masks keeps its tables there."
          when :present
            say "config/database.yml already names a #{options[:database]} database. masks keeps its tables there."
          when :exposed
            say "This app connects to Postgres as a role holding SUPERUSER or BYPASSRLS, which sees through", :yellow
            say "row-level security, so masks refuses every request that needs a tenant. Create a role without", :yellow
            say "either that can create databases, and name it under default in config/database.yml:", :yellow
            say ""
            say "  psql postgres -c \"CREATE ROLE #{app_prefix} LOGIN CREATEDB PASSWORD '#{app_prefix}'\""
            say ""
            say "  username: #{app_prefix}"
            say "  password: #{app_prefix}"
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

        def say_public_origin
          if engine? && !manager?
            say "Before you deploy, set MASKS_PUBLIC_ORIGIN_TEMPLATE to the address masks answers at, such as"
            say "#{origin_example}. masks builds the issuer and every emailed link from it, and"
            say "refuses to boot in production without it."
          else
            say "In production, masks keeps the address its setup screen was first opened at, and builds the"
            say "issuer and every emailed link from it. To name the address yourself, set"
            say "MASKS_PUBLIC_ORIGIN_TEMPLATE to #{origin_example}."
          end

          say ""
        end

        def say_cache_store
          say "masks holds one-time sign-in state, rate limits, and health findings in Rails.cache, so"
          say "every process that serves it must share one cache store, such as :solid_cache_store,"
          say ":redis_cache_store or :mem_cache_store. In production, masks refuses to boot on"
          say ":memory_store or :null_store."

          if Server::Configuration.unshared_cache_store?(cache_store)
            say ""
            say "This app's cache_store in production is #{Array(cache_store).first.inspect}. Change it before you deploy.", :yellow
          end

          say ""
        end

        def cache_store
          path = File.join(destination_root, "config/environments/production.rb")
          named = File.read(path)[PRODUCTION_CACHE_STORE, 1] if File.exist?(path)
          return named.to_sym if named

          ::Rails.application&.config&.cache_store if defined?(::Rails.application)
        end

        def say_server_setup
          say "To set up the first account:"
          say ""
          say "  1. Run bin/rails db:encryption:init, and add the keys it prints to bin/rails credentials:edit."
          say "  2. Run bin/rails db:prepare."
          say "  3. Run MASKS_TENANT=app bin/rails masks:tenants. It prints a setup token."
          say "  4. Start the app with MASKS_TENANT=app, open /login, and enter the token."
        end

        def say_server_database
          say "masks keeps its tables in the primary database. On Postgres, connect as a role holding"
          say "neither SUPERUSER nor BYPASSRLS, and set config.active_record.schema_format = :sql, since"
          say "row-level security does not survive a schema.rb. On SQLite and MySQL, masks guards each tenant"
          say "table with triggers, and bin/rails db:migrate puts them back after every migration. On MySQL,"
          say "migrate as a user holding TRIGGER, and serve as one holding only SELECT, INSERT, UPDATE, DELETE, and EXECUTE."
          say ""
        end
    end
  end
end
