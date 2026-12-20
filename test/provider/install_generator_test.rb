require_relative "test_helper"
require "rails/generators/test_case"
require "generators/masks/install/install_generator"

class InstallGeneratorTest < Rails::Generators::TestCase
  tests Masks::Generators::InstallGenerator
  destination File.join(Dir.tmpdir, "masks-install-#{SecureRandom.hex(4)}")

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "config"))
    File.write(File.join(destination_root, "config/routes.rb"), "Rails.application.routes.draw do\nend\n")
  end

  test "engine mode mounts masks at a path, with a database and a tenant of its own" do
    run_generator %w[--at /auth]

    assert_file "config/initializers/masks.rb" do |initializer|
      assert_match "config.masks.mode = :engine", initializer
      assert_match "config.masks.database = :masks", initializer
      assert_match 'config.masks.tenant = "app"', initializer
      assert_match "config.masks.manage = false", initializer
    end
    assert_file "config/routes.rb", %r{mount Masks::Server::Engine, at: "/auth"}
  end

  test "without --manager, the seed names the tenant, opens signup, and adds a development account" do
    output = run_generator %w[--at /auth --no-database-tasks]

    assert_file "db/seeds.rb" do |seeds|
      assert_match(/\AMasks\.seed do\n  settings name: "[^"]+"\n  policy signup: true\n\n  actor "[a-z0-9._-]+", email: "[^"]+@[^"]+", password: "[\w-]+-development" if Rails\.env\.development\?\nend\n\z/, seeds)
      assert_no_match "manager", seeds
    end
    assert_match "serves no /auth/manage", output
    assert_match "--manager EMAIL", output
  end

  test "test/test_helper.rb includes Masks::Testing once" do
    FileUtils.mkdir_p(File.join(destination_root, "test"))
    File.write(File.join(destination_root, "test/test_helper.rb"), "module ActiveSupport\n  class TestCase\n    fixtures :all\n  end\nend\n")

    output = run_generator %w[--at /auth --no-database-tasks]

    assert_file "test/test_helper.rb", "module ActiveSupport\n  class TestCase\n    include Masks::Testing\n    fixtures :all\n  end\nend\n"
    assert_match "sign_in \"ada\"", output

    run_generator %w[--at /auth --no-database-tasks]

    assert_file "test/test_helper.rb" do |helper|
      assert_equal 1, helper.scan("Masks::Testing").length
    end
  end

  test "an app without test/test_helper.rb is left alone" do
    run_generator %w[--at /auth --no-database-tasks]

    assert_no_file "test/test_helper.rb"
  end

  test "with --manager, /manage stays on and the seed names its first manager" do
    run_generator %w[--at /auth --manager ada@example.com --no-database-tasks]

    assert_file "config/initializers/masks.rb" do |initializer|
      assert_no_match "config.masks.manage", initializer
    end
    assert_file "db/seeds.rb", /manager "ada@example\.com"/
  end

  test "engine mode says every process must share one cache store" do
    output = run_generator %w[--at /auth]

    assert_match "share one cache store", output
    assert_match "refuses to boot on", output
  end

  test "the cache store warning reads production's store" do
    FileUtils.mkdir_p(File.join(destination_root, "config/environments"))
    production = File.join(destination_root, "config/environments/production.rb")

    File.write(production, "Rails.application.configure do\n  config.cache_store = :solid_cache_store\nend\n")
    assert_no_match "Change it before you deploy", run_generator(%w[--at /auth --no-database-tasks])

    File.write(production, "Rails.application.configure do\n  config.cache_store = :memory_store\nend\n")
    assert_match "cache_store in production is :memory_store. Change it before you deploy", run_generator(%w[--at /auth --no-database-tasks])
  end

  test "without /manage, the generator says production needs the public address" do
    assert_match "refuses to boot in production without it", run_generator(%w[--at /auth --no-database-tasks])
    assert_no_match "refuses to boot in production without it", run_generator(%w[--at /auth --manager ada@example.com --no-database-tasks --force])
  end

  test "a Dockerfile gains the OpenSSL headers where it builds gems, once" do
    dockerfile = File.join(destination_root, "Dockerfile")
    File.write(dockerfile, <<~DOCKERFILE)
      RUN apt-get update -qq && \\
          apt-get install --no-install-recommends -y curl libvips
      RUN apt-get update -qq && \\
          apt-get install --no-install-recommends -y build-essential git pkg-config
    DOCKERFILE

    2.times { run_generator %w[--at /auth --no-database-tasks] }

    assert_file "Dockerfile" do |held|
      assert_equal 1, held.scan("libssl-dev").length
      assert_match "-y build-essential libssl-dev git pkg-config", held
      assert_match "-y curl libvips\n", held
    end
  end

  test "a Dockerfile with no build packages is left alone" do
    File.write(File.join(destination_root, "Dockerfile"), "FROM ruby:4.0\n")

    run_generator %w[--at /auth --no-database-tasks]

    assert_file "Dockerfile", "FROM ruby:4.0\n"
  end

  test "server mode leaves the cache store to the image" do
    output = run_generator %w[--mode server]

    assert_no_match "share one cache store", output
  end

  test "it stops before it writes anything when the client is already mounted at that path" do
    routes = File.join(destination_root, "config/routes.rb")
    held = "Rails.application.routes.draw do\n  mount Masks::Rails::Engine, at: \"/auth\"\nend\n"
    File.write(routes, held)

    errors = capture(:stderr) { assert_raises(SystemExit) { run_generator %w[--no-database-tasks] } }

    assert_match "already mounts Masks::Rails::Engine at /auth", errors
    assert_match "--at /id", errors
    assert_equal held, File.read(routes)
    assert_no_file "config/initializers/masks.rb"

    run_generator %w[--at /id --no-database-tasks]
    assert_file "config/routes.rb", %r{mount Masks::Server::Engine, at: "/id"}
  end

  test "engine mode on a subdomain mounts masks at the root of that host" do
    run_generator %w[--host auth.example.com]

    assert_file "config/routes.rb",
                %r{constraints\(host: "auth.example.com"\) \{ mount Masks::Server::Engine, at: "/" \}}
  end

  test "server mode mounts masks at the root and keeps it in the primary database" do
    run_generator %w[--mode server]

    assert_file "config/initializers/masks.rb" do |initializer|
      assert_match "config.masks.mode = :server", initializer
      assert_no_match "config.masks.database", initializer
    end
    assert_file "config/routes.rb", %r{mount Masks::Server::Engine, at: "/"}
  end

  test "a host with no schedule gets one that includes the engine's jobs, once" do
    run_generator %w[--at /auth]
    run_generator %w[--at /auth]

    assert_file "config/recurring.yml" do |schedule|
      assert_equal 1, schedule.scan("Masks::Server::Recurring.inline").size
      assert_match "production:", schedule
    end
  end

  test "a host schedule with a default block gets the engine's jobs there, once" do
    File.write(File.join(destination_root, "config/recurring.yml"), <<~YAML)
      default: &default
        tidy:
          class: TidyJob
          schedule: every day

      production:
        <<: *default
    YAML

    run_generator %w[--at /auth]
    run_generator %w[--at /auth]

    assert_file "config/recurring.yml" do |schedule|
      assert_equal 1, schedule.scan(Masks::Server::Recurring::INCLUDE).size
      assert_match(/\Adefault: &default\n#{Regexp.escape(Masks::Server::Recurring::INCLUDE)}\n  tidy:/, schedule)
    end
  end

  test "a host schedule written per environment gets the engine's jobs in each" do
    File.write(File.join(destination_root, "config/recurring.yml"), "development:\n  tidy:\n    class: TidyJob\n    schedule: every day\n\nproduction:\n  tidy:\n    class: TidyJob\n    schedule: every day\n")

    run_generator %w[--at /auth]

    assert_file "config/recurring.yml" do |schedule|
      assert_equal 2, schedule.scan(Masks::Server::Recurring::INCLUDE).size
    end
  end

  test "the generator says what the schedule needs from the host" do
    output = run_generator %w[--at /auth]

    assert_match "maintenance queue", output
  end

  SINGLE_DATABASE = <<~YAML
    default: &default
      adapter: postgresql
      encoding: unicode
      pool: <%= ENV.fetch("RAILS_MAX_THREADS") { 5 } %>

    development:
      <<: *default
      database: shop_development
      # The specified database role being used to connect to PostgreSQL.
      #username: shop

    test:
      <<: *default
      database: shop_test

    production:
      primary: &primary_production
        <<: *default
        database: shop_production
        username: shop
        password: <%= Rails.application.credentials.dig(:database, :password) %>
      cache:
        <<: *primary_production
        database: shop_production_cache
        migrations_paths: db/cache_migrate
  YAML

  test "a single-database database.yml gains a primary and a masks entry in each environment" do
    File.write(File.join(destination_root, "config/database.yml"), SINGLE_DATABASE)

    output = run_generator %w[--at /auth --no-database-tasks]

    assert_match "gained a masks entry", output
    assert_file "config/database.yml" do |yml|
      assert_match(/^development:\n  primary: &primary_development\n    <<: \*default\n    database: shop_development\n/, yml)
      assert_match(/^  masks:\n    <<: \*primary_development\n    database: \S+_development_masks\n    migrations_paths: <%= Masks::Server::Engine.root.join\("db\/migrate"\) %>\n    schema_dump: false\n/, yml)
      assert_match(/^  masks:\n    <<: \*primary_test\n/, yml)
      assert_equal 3, yml.scan(/^  masks:$/).size
    end
  end

  test "an environment with named databases keeps its primary anchor and gains a masks entry after the rest" do
    File.write(File.join(destination_root, "config/database.yml"), SINGLE_DATABASE)

    run_generator %w[--at /auth --no-database-tasks]

    assert_file "config/database.yml" do |yml|
      assert_equal 1, yml.scan("primary: &primary_production").size
      assert_match(/migrations_paths: db\/cache_migrate\n  masks:\n    <<: \*primary_production\n    database: \S+_production_masks\n/, yml)
    end
  end

  test "a database.yml that already names masks is left alone" do
    File.write(File.join(destination_root, "config/database.yml"), SINGLE_DATABASE)

    run_generator %w[--at /auth --no-database-tasks]
    written = File.read(File.join(destination_root, "config/database.yml"))
    output = run_generator %w[--at /auth --no-database-tasks]

    assert_match "already names a masks database", output
    assert_equal written, File.read(File.join(destination_root, "config/database.yml"))
  end

  test "a SQLite app gains a masks database in a file of its own" do
    sqlite = "default: &default\n  adapter: sqlite3\n\ndevelopment:\n  <<: *default\n  database: storage/development.sqlite3\n"
    File.write(File.join(destination_root, "config/database.yml"), sqlite)

    output = run_generator %w[--at /auth --no-database-tasks]

    assert_match "gained a masks entry", output
    assert_file "config/database.yml" do |yml|
      assert_match(/^  masks:\n    <<: \*primary_development\n    database: storage\/development_masks\.sqlite3\n/, yml)
    end
  end

  test "a MySQL app gains a masks database of its own, on either MySQL adapter" do
    %w[trilogy mysql2].each do |adapter|
      mysql = "default: &default\n  adapter: #{adapter}\n  encoding: utf8mb4\n\ndevelopment:\n  <<: *default\n  database: app_development\n"
      File.write(File.join(destination_root, "config/database.yml"), mysql)

      output = run_generator %w[--at /auth --no-database-tasks]

      assert_match "gained a masks entry", output
      assert_file "config/database.yml" do |yml|
        assert_match(/^  masks:\n    <<: \*primary_development\n    database: \w+_development_masks\n/, yml)
        assert_match(/adapter: #{adapter}/, yml)
      end
    end
  end

  test "a database.yml the generator cannot read is left alone, and the generator says so" do
    four_spaces = "default: &default\n    adapter: postgresql\n\ndevelopment:\n    <<: *default\n    database: shop_development\n"
    File.write(File.join(destination_root, "config/database.yml"), four_spaces)

    output = run_generator %w[--at /auth]

    assert_match "no environment the generator can read", output
    assert_match "Add a database of its own for masks to config/database.yml", output
    assert_no_match "already names a masks database", output
    assert_equal four_spaces, File.read(File.join(destination_root, "config/database.yml"))
  end

  test "with no database.yml the generator says what to add" do
    output = run_generator %w[--at /auth]

    assert_match "Add a database of its own for masks to config/database.yml", output
    assert_match "bin/rails db:prepare and bin/rails db:seed", output
  end

  test "db/seeds.rb names the first manager once, however often the generator runs" do
    run_generator %w[--at /auth --manager ada@example.com --no-database-tasks]
    run_generator %w[--at /auth --manager ada@example.com --no-database-tasks]

    assert_file "db/seeds.rb" do |seeds|
      assert_equal 1, seeds.scan("Masks.seed").size
      assert_match SEEDED_MANAGER, seeds
    end
  end

  SEEDED_MANAGER = /\AMasks\.seed do
  manager "ada@example\.com",
          password: Rails\.env\.development\? \? "[\w-]+-development" : ENV\["MASKS_MANAGER_PASSWORD"\],
          otp_secret: Rails\.env\.development\? \? "[A-Z2-7]{32}" : ENV\["MASKS_MANAGER_OTP_SECRET"\]
end
\z/

  test "an existing db/seeds.rb keeps what it had and gains the manager after it" do
    FileUtils.mkdir_p(File.join(destination_root, "db"))
    File.write(File.join(destination_root, "db/seeds.rb"), "Post.create!(title: \"Hello\")\n")

    output = run_generator %w[--at /auth --manager ada@example.com --no-database-tasks]

    assert_file "db/seeds.rb" do |seeds|
      assert_match(/\APost\.create!\(title: "Hello"\)\n\nMasks\.seed do\n  manager "ada@example\.com",\n/, seeds)
    end
    assert_match 'seeds the first manager, "ada@example.com"', output
    assert_match "with the password", output
  end

  test "running again with --manager adds the manager to the Masks.seed block already there" do
    run_generator %w[--at /auth --no-database-tasks]
    File.write(File.join(destination_root, "db/seeds.rb"), "\nPost.create!\n", mode: "a")
    2.times { run_generator %w[--at /auth --manager ada@example.com --no-database-tasks --force] }

    assert_file "db/seeds.rb" do |seeds|
      assert_equal 1, seeds.scan("Masks.seed").size
      assert_equal 1, seeds.scan('manager "ada@example.com"').size
      assert_match(/\AMasks\.seed do\n  settings .*\n  policy signup: true\n\n  actor .*\n\n  manager "ada@example\.com",\n.*\n.*\nend\n\nPost\.create!\n\z/, seeds)
    end
  end

  test "a superuser is caught before the app's database exists" do
    skip "only Postgres has roles that see through row-level security" unless Masks::Server.database == "postgres"

    held = ActiveRecord::Base.configurations
    served = held.configs_for(env_name: "test", name: "masks").configuration_hash.merge(database: "masks_not_created")

    { { username: "postgres", password: "postgres" } => true, {} => false }.each do |role, exposed|
      ActiveRecord::Base.configurations = { "test" => { "masks" => served.merge(role).stringify_keys } }

      assert_equal exposed, generator(%w[--at /auth]).send(:exposed_role?)
    end
  ensure
    ActiveRecord::Base.configurations = held if held
  end

  test "server mode says how to set up the first account, and names no seeded one" do
    output = run_generator %w[--mode server]

    assert_match "bin/rails masks:tenants. It prints a setup token", output
    assert_match "db:encryption:init", output
    assert_no_match "with the password", output
  end

  test "server mode seeds no manager, because the image prints a setup token" do
    run_generator %w[--mode server]

    assert_no_file "db/seeds.rb"
  end

  test "puma serves LDAP only when asked, after one run or two" do
    File.write(File.join(destination_root, "config/puma.rb"), "threads 3, 3\n")

    run_generator %w[--at /auth]

    assert_file "config/puma.rb" do |puma|
      assert_no_match "masks_ldap", puma
    end

    run_generator %w[--at /auth --ldap]
    run_generator %w[--at /auth --ldap]

    assert_file "config/puma.rb" do |puma|
      assert_equal 1, puma.scan("plugin :masks_ldap").size
    end
  end
end
