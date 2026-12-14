require "rails/generators/base"

module Masks
  module Generators
    class MailerGenerator < ::Rails::Generators::Base
      source_root Masks::Server::Engine.root.join("app/views").to_s

      PATHS = %w[layouts/masks/server/mailer.html.erb layouts/masks/server/mailer.text.erb masks/server/actor_mailer
                 masks/server/sender_mailer].freeze

      desc "Copy the email layout and each email's template into app/views, so this app's copies win over the gem's."

      def copy_mailer_views
        PATHS.each do |path|
          File.directory?(File.join(self.class.source_root, path)) ? directory(path, "app/views/#{path}") : copy_file(path, "app/views/#{path}")
        end
      end

      def say_what_changed
        say ""
        say "The emails now come from app/views. The subject and the message of each email stay editable in", :green
        say "/manage and in Masks.seed with mail_template; these files are the HTML and text around them."
        say ""
      end
    end
  end
end
