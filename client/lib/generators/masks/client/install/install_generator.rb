require "rails/generators/base"

module Masks
  module Client
    module Generators
      class InstallGenerator < ::Rails::Generators::Base
        SERVER_MOUNT = /^ {2}mount Masks::Server::Engine,? *(?:at:|=>) *["']([^"']+)["']/

        source_root File.expand_path("templates", __dir__)

        def self.exit_on_failure? = true

        desc "Mount the masks client engine, write an initializer, and say what to set."

        class_option :mount, type: :string, default: "/auth",
                     desc: "Where to mount the engine"
        class_option :resource, type: :string, default: nil,
                     desc: "This app's resource identifier, if it is also a resource server"

        def check_mount
          return if behavior == :revoke

          path = File.join(destination_root, "config/routes.rb")
          taken = File.exist?(path) && File.read(path).scan(SERVER_MOUNT).flatten.any? { |at| at.chomp("/") == options[:mount].chomp("/") }
          return unless taken

          raise Thor::Error, "config/routes.rb already mounts Masks::Server::Engine at #{options[:mount]}. Nothing was changed. " \
                             "Run the generator again with --mount and another path, such as --mount /sign-in."
        end

        def create_initializer
          @mount_path = options[:mount]
          @resource = options[:resource]

          template "masks_client.rb.tt", "config/initializers/masks_client.rb"
        end

        def mount_engine
          route %(mount Masks::Rails::Engine, at: "#{options[:mount]}")
        end

        def ignore_credentials
          create_file ".gitignore" unless File.exist?(File.join(destination_root, ".gitignore"))
          append_to_file ".gitignore", "\n# masks: what the handshake gave this app\n/config/masks.json\n"
        end

        def say_what_is_left
          say ""
          say "masks is mounted at #{options[:mount]}.", :green
          say ""
          say "  1. Set MASKS_ISSUER in the environment, or edit the initializer."
          say "     Set config.resource there too, to this app's own https address. The handshake needs it." if @resource.nil?
          say "  2. Start the app and open #{options[:mount]}/handshake."
          say "  3. Approve it at your masks server. The credentials land in"
          say "     config/masks.json, which the generator has gitignored."
          say ""
          say "Include Masks::Rails::Authentication in the controllers that want"
          say "it, or set config.authenticate_everything = true to have it on all"
          say "of them. Nothing is included for you."
          say ""
        end
      end
    end
  end
end
