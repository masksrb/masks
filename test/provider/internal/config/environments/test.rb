Rails.application.configure do
  config.logger = Logger.new(IO::NULL)
  config.active_support.deprecation = :silence
  config.active_record.maintain_test_schema = false
  config.active_job.queue_adapter = :test
  config.cache_store = :memory_store
  config.action_dispatch.show_exceptions = :none
  config.hosts.clear
  config.secret_key_base = "a-host-app-secret-key-base-that-masks-must-never-sign-with"
  config.session_store :cookie_store, key: "_host_session"
end
