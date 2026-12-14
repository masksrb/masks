require "rails/generators/base"

module Masks
  module Generators
    class ClientGenerator < ::Rails::Generators::Base
      SEEDS = "db/seeds.rb".freeze
      KEY = /\A[a-z0-9][a-z0-9._-]*\z/

      desc "Add a client to the Masks.seed block in db/seeds.rb, and say what it expects."

      argument :key, type: :string, desc: "The client id, such as shop-web"

      class_option :redirect_uri, type: :array, default: [],
                   desc: "A redirect URI the client sends people back to. Repeat it for more than one."
      class_option :name, type: :string, default: nil, desc: "The name shown at sign-in; the key when left out"
      class_option :url, type: :string, default: nil, desc: "The client's site, for the consent screen"
      class_option :preset, type: :string, default: nil, desc: "A preset such as grafana, which fills in the redirect URIs"
      class_option :scopes, type: :array, default: nil, desc: "The scopes the client may ask for; openid profile email when left out"
      class_option :public, type: :boolean, default: false, desc: "A public client, such as a browser or mobile app, with no secret"

      def check_key
        raise Thor::Error, "a client key is lower case letters, digits, dots, dashes, and underscores, and #{key.inspect} is not" unless key.match?(KEY)
        raise Thor::Error, "name a redirect URI with --redirect-uri, or a preset with --preset" if options[:redirect_uri].empty? && options[:preset].nil?
      end

      def add_client
        path = File.join(destination_root, SEEDS)
        held = File.exist?(path) ? File.read(path) : ""

        if held.match?(/^\s*client #{Regexp.escape(key.inspect)}[,\s]/)
          @present = true
          return
        end

        if (block = held.match(/^Masks\.seed do\n(?<body>.*?)^end\n/m))
          create_file path, "#{block.pre_match}Masks.seed do\n#{block[:body]}#{line}\nend\n#{block.post_match}", force: true
        elsif held.empty?
          create_file path, "Masks.seed do\n#{line}\nend\n"
        else
          append_to_file SEEDS, "\nMasks.seed do\n#{line}\nend\n"
        end
      end

      def say_what_is_left
        say ""

        if @present
          say "db/seeds.rb already declares the client #{key}, so it was left alone.", :yellow
          say ""
          return
        end

        say "db/seeds.rb declares the client #{key}.", :green
        say ""
        say "Run bin/rails db:seed to create it. The client id is #{key}."
        say "The seed prints the client secret once, on the run that creates it. Set a MASKS_#{key.upcase.tr('.-', '__')}_SECRET" unless options[:public]
        say "variable and pass client_secret_env: #{"MASKS_#{key.upcase.tr('.-', '__')}_SECRET".inspect} in the seed to choose it yourself." unless options[:public]
        say "It sends people back to #{options[:redirect_uri].join(', ')} after sign-in." if options[:redirect_uri].any?
        say ""
      end

      private

        def line
          attributes = []
          attributes << "name: #{options[:name].inspect}" if options[:name]
          attributes << "preset: #{options[:preset].inspect}" if options[:preset]
          attributes << "url: #{options[:url].inspect}" if options[:url]
          attributes << "redirect_uris: #{options[:redirect_uri].inspect}" if options[:redirect_uri].any?
          attributes << "scopes: #{options[:scopes].inspect}" if options[:scopes]
          attributes << 'token_endpoint_auth_method: "none"' if options[:public]

          "  client #{key.inspect}, #{attributes.join(', ')}"
        end
    end
  end
end
