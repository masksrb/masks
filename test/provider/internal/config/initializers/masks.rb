Rails.application.configure do
  config.masks.mode = :engine
  config.masks.database = :masks
  config.masks.tenant = "app"
end
