require "rails/generators/base"

module Masks
  module Generators
    class ViewsGenerator < ::Rails::Generators::Base
      source_root Masks::Server::Engine.root.join("app/views").to_s

      GROUPS = {
        "layout" => %w[layouts/masks/server/application.html.erb],
        "logins" => %w[masks/server/logins],
        "account" => %w[masks/server/account],
        "refusals" => %w[masks/server/refusals]
      }.freeze

      desc "Copy the sign-in pages' layout and partials into app/views, so this app's copies win over the gem's."

      class_option :only, type: :array, default: GROUPS.keys,
                   desc: "The groups to copy: #{GROUPS.keys.join(', ')}"

      def copy_views
        unknown = options[:only] - GROUPS.keys
        raise Thor::Error, "masks:views copies #{GROUPS.keys.join(', ')}, and there is no group called #{unknown.join(', ')}" if unknown.any?

        options[:only].each do |group|
          GROUPS.fetch(group).each do |path|
            File.directory?(File.join(self.class.source_root, path)) ? directory(path, "app/views/#{path}") : copy_file(path, "app/views/#{path}")
          end
        end
      end

      def say_what_changed
        say ""
        say "These views now come from app/views.", :green
        say "A partial under masks/server/logins/ shows only when the browser has JavaScript off. Otherwise a script"
        say "draws the prompts. Change their words in config/locales and their look with a theme."
        say "The views can change between releases, so read a release's notes before upgrading."
        say ""
      end
    end
  end
end
