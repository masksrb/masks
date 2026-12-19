ENV["RAILS_ENV"] = "test"

require "combustion"

Combustion.path = "."
Combustion.initialize! :active_record, :active_job, :action_controller, :action_mailer, :action_view,
                       database_reset: false, database_migrate: false, load_schema: File.exist?("db/schema.rb") do
  config.paths["config/database"] = File.join(__dir__, "database.yml")
  config.active_record.maintain_test_schema = false
  config.action_dispatch.show_exceptions = :rescuable
  config.active_job.queue_adapter = :test
  config.cache_store = :memory_store
  config.logger = Logger.new(IO::NULL)

  config.masks.mode = :engine
  config.masks.database = :masks
  config.masks.tenant = "app"
end

require "rails/test_help"

ActiveRecord::Tasks::DatabaseTasks.with_temporary_pool_for_each(env: "test", name: "masks") do |pool|
  ActiveRecord::Tasks::DatabaseTasks.load_schema(pool.db_config)
end

Masks::Server.instance_variable_set(:@vite_ruby, ViteRuby.new(root: ENV.fetch("MASKS_SERVER_ROOT", "/rails"), mode: "test").tap { |vite| vite.logger = Rails.logger })

class ActiveSupport::TestCase
  include Masks::Testing
end
