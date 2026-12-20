module Masks
  module Server
    class Engine < ::Rails::Engine
      isolate_namespace Masks::Server

      config.before_configuration do |app|
        app.config.masks = Configuration.defaults(credentials: Configuration.credentials(app))

        unless app.root.join("config/vite.json").exist?
          ViteRuby.reload_with(**Server.vite_options)
          ENV["VITE_RUBY_SKIP_ASSETS_PRECOMPILE_EXTENSION"] ||= "true"
        end
      end

      middleware.use BrowserAccess
      middleware.use Tenancy::Middleware

      initializer "masks_server.forwarded_app" do |app|
        app.middleware.insert 0, ForwardedApp
      end

      config.after_initialize do |app|
        app.config.masks.themes_path ||= app.root.join("themes").to_s
        app.config.masks.log_events = app.config.masks.mode == :engine if app.config.masks.log_events.nil?

        Configuration.validate!(
          app.config.masks,
          local: ::Rails.env.local?,
          building: ENV["SECRET_KEY_BASE_DUMMY"].present?,
          cache_store: app.config.cache_store,
          action_mailer: app.config.action_mailer
        )

        app.config.masks.presets_path ||= app.root.join("presets").to_s
        Extensions.validate! if Extensions.any? || File.directory?(app.config.masks.presets_path)

        middleware.insert_before Tenancy::Middleware, Isolation if app.config.masks.mode == :engine || app.config.api_only
      end

      initializer "masks_server.journeys" do
        ActiveSupport.on_load(:active_job) do
          require_relative "journey_serializer"

          ActiveJob::Serializers.add_serializers(JourneySerializer)
        end
      end

      initializer "masks_server.jobs" do
        ActiveSupport.on_load(:active_job) { include Masks::Job }
      end

      initializer "masks_server.metrics" do
        RequestMetrics.subscribe
      end

      initializer "masks_server.event_log" do
        ActiveSupport::Notifications.subscribe(NOTIFIED_PATTERN, EventLog)
      end

      initializer "masks_server.tenant_setting" do
        ActiveSupport.on_load(:active_record_postgresqladapter) do
          set_callback :checkout, :after, -> { Tenancy.adopt(self) }
        end

        MigratedSchema.install
        SQLite.install
        MySQL.install
      end

      initializer "masks_server.static" do |app|
        app.middleware.use Rack::Static,
                           urls: %w[/masks-public /masks-assets],
                           root: root.join("public").to_s,
                           header_rules: [
                             [ :all, { "cache-control" => "public, max-age=3600" } ],
                             [ "/masks-assets", { "cache-control" => "public, max-age=31536000, immutable" } ]
                           ]
      end

      initializer "masks_server.well_known" do |app|
        app.routes.prepend { Masks::Server::WellKnown.draw(self, app.routes) }
      end

      initializer "masks_server.routes" do
        ActionDispatch::Routing::RouteSet.prepend(Routes::Set)
        ActionDispatch::Routing::Mapper.include(Routes::Mapper)
      end

      initializer "masks_server.masked_paths", after: :load_config_initializers do |app|
        next unless app.config.masks.mode == :engine

        if app.config.public_file_server.enabled
          app.middleware.insert_before ::ActionDispatch::Static, Routes::Middleware
        else
          app.middleware.insert_before ::ActionDispatch::Executor, Routes::Middleware
        end

        app.middleware.insert_before Routes::Middleware, Testing::Middleware if ::Rails.env.test?
      end

      initializer "masks_server.migrations", after: :load_config_initializers do |app|
        next if app.config.masks.mode == :engine
        next if app.root.to_s == root.to_s

        config.paths["db/migrate"].expanded.each { |path| app.config.paths["db/migrate"] << path }
      end
    end
  end
end
