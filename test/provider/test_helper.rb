ENV["RAILS_ENV"] = "test"

require "combustion"

Dir.chdir(__dir__)
Combustion.path = "internal"
Combustion.initialize! :active_record, :active_job, :action_controller, :action_mailer, :action_view, database_migrate: false

require "rails/test_help"

ActiveRecord::Tasks::DatabaseTasks.with_temporary_pool_for_each(env: "test", name: "masks") do |pool|
  ActiveRecord::Tasks::DatabaseTasks.load_schema(pool.db_config)
end
Rails.application.load_seed

Masks::Server.instance_variable_set(:@vite_ruby, ViteRuby.new(root: ENV.fetch("MASKS_SERVER_ROOT", "/rails"), mode: "test").tap { |vite| vite.logger = Rails.logger })

class EngineModeTest < ActionDispatch::IntegrationTest
  PASSWORD = "a-long-enough-password".freeze

  def tenant
    @tenant ||= Masks::Server::Tenant.find_by!(subdomain: "app")
  end

  def create_actor(nickname: "ada-#{SecureRandom.hex(3)}")
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::Actor.create!(nickname: nickname, password: PASSWORD) }
  end

  def sign_in(actor, path: "/auth")
    post "#{path}/login", params: { event: "identify", identifier: actor.nickname }, as: :json
    post "#{path}/login", params: { event: "password", password: PASSWORD }, as: :json
    JSON.parse(response.body)
  end

  teardown do
    Masks::Server::Tenancy.clear!
    Rails.cache.clear
  end
end
