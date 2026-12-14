module Masks
  module Rails
    class Engine < ::Rails::Engine
      isolate_namespace Masks::Rails

      config.masks = Masks::Rails.config

      config.after_initialize do
        Masks::Rails.config.offline! if Masks::Rails.config.offline
      end

      initializer "masks.importmap", before: "importmap" do |app|
        app.config.importmap.paths << root.join("config/importmap.rb") if app.config.respond_to?(:importmap)
      end

      initializer "masks.authentication" do
        ActiveSupport.on_load(:action_controller) do
          include Masks::Rails::Authentication if Masks::Rails.config.authenticate_everything
        end
      end
    end
  end
end
