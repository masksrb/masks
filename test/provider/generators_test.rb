require_relative "test_helper"
require "rails/generators/test_case"
require "generators/masks/views/views_generator"
require "generators/masks/mailer/mailer_generator"
require "generators/masks/client/client_generator"

class ViewsGeneratorTest < Rails::Generators::TestCase
  tests Masks::Generators::ViewsGenerator
  destination File.join(Dir.tmpdir, "masks-views")

  setup { prepare_destination }

  test "every group is copied under app/views with the gem's paths" do
    output = run_generator

    assert_file "app/views/layouts/masks/server/application.html.erb"
    assert_file "app/views/masks/server/logins/_identify.html.erb"
    assert_file "app/views/masks/server/logins/_consent.html.erb"
    assert_file "app/views/masks/server/account/index.html.erb"
    assert_file "app/views/masks/server/refusals/show.html.erb"
    assert_no_file "app/views/layouts/masks/server/mailer.html.erb"
    assert_match "now come from app/views", output
  end

  test "--only copies the groups named" do
    run_generator %w[--only logins]

    assert_file "app/views/masks/server/logins/_identify.html.erb"
    assert_no_file "app/views/layouts/masks/server/application.html.erb"
    assert_no_file "app/views/masks/server/account/index.html.erb"
  end

  test "a group that does not exist is refused by name" do
    said = capture(:stderr) { run_generator %w[--only emails] }

    assert_match "no group called emails", said
    assert_no_file "app/views/masks/server/logins/_identify.html.erb"
  end

  test "a copied partial is the gem's partial" do
    run_generator %w[--only logins]

    assert_file "app/views/masks/server/logins/_identify.html.erb", File.read(Masks::Server::Engine.root.join("app/views/masks/server/logins/_identify.html.erb"))
  end
end

class MailerGeneratorTest < Rails::Generators::TestCase
  tests Masks::Generators::MailerGenerator
  destination File.join(Dir.tmpdir, "masks-mailer")

  setup { prepare_destination }

  test "the mailer layouts and each email template are copied" do
    run_generator

    assert_file "app/views/layouts/masks/server/mailer.html.erb"
    assert_file "app/views/layouts/masks/server/mailer.text.erb"
    assert_file "app/views/masks/server/actor_mailer/invitation.html.erb"
    assert_file "app/views/masks/server/actor_mailer/invitation.text.erb"
    assert_file "app/views/masks/server/actor_mailer/_message.html.erb"
    assert_file "app/views/masks/server/sender_mailer/trial.html.erb"
    assert_no_file "app/views/masks/server/logins/_identify.html.erb"
  end
end

class ClientGeneratorTest < Rails::Generators::TestCase
  tests Masks::Generators::ClientGenerator
  destination File.join(Dir.tmpdir, "masks-client")

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "db"))
  end

  test "a client is added inside an existing Masks.seed block, and the output says what to run" do
    File.write(File.join(destination_root, "db/seeds.rb"), "Masks.seed do\n  settings name: \"Shop\"\n  policy signup: true\nend\n")

    output = run_generator %w[shop-web --redirect-uri http://localhost:5173/callback --name Shop]

    assert_file "db/seeds.rb", "Masks.seed do\n  settings name: \"Shop\"\n  policy signup: true\n  client \"shop-web\", name: \"Shop\", redirect_uris: [\"http://localhost:5173/callback\"]\nend\n"
    assert_match "bin/rails db:seed", output
    assert_match "The client id is shop-web", output
    assert_match "http://localhost:5173/callback", output
    assert_match "MASKS_SHOP_WEB_SECRET", output
  end

  test "a seed file without a block gets one, and an empty file is created" do
    run_generator %w[shop-web --redirect-uri shop://callback]

    assert_file "db/seeds.rb", "Masks.seed do\n  client \"shop-web\", redirect_uris: [\"shop://callback\"]\nend\n"

    File.write(File.join(destination_root, "db/seeds.rb"), "Rails.logger.info(\"seeding\")\n")
    run_generator %w[kiosk --redirect-uri https://kiosk.example.com/callback]

    assert_file "db/seeds.rb", "Rails.logger.info(\"seeding\")\n\nMasks.seed do\n  client \"kiosk\", redirect_uris: [\"https://kiosk.example.com/callback\"]\nend\n"
  end

  test "the rest of the seed file is kept byte for byte, backslashes included" do
    held = "Masks.seed do\n  settings name: \"A\\\\B \\\\0\"\nend\n\nputs \"done\"\n"
    File.write(File.join(destination_root, "db/seeds.rb"), held)

    run_generator %w[kiosk --redirect-uri https://kiosk.example.com/callback]

    assert_file "db/seeds.rb", held.sub("end\n", "  client \"kiosk\", redirect_uris: [\"https://kiosk.example.com/callback\"]\nend\n")
  end

  test "a client declared already is left alone" do
    File.write(File.join(destination_root, "db/seeds.rb"), "Masks.seed do\n  client \"shop-web\", redirect_uris: [\"shop://callback\"]\nend\n")

    output = run_generator %w[shop-web --redirect-uri shop://other]

    assert_file "db/seeds.rb", "Masks.seed do\n  client \"shop-web\", redirect_uris: [\"shop://callback\"]\nend\n"
    assert_match "already declares the client shop-web", output
  end

  test "a public client, a preset, scopes, and a url are written as the seed takes them" do
    run_generator %w[spa --redirect-uri https://spa.example.com/callback --public --scopes openid orders --url https://spa.example.com]
    run_generator %w[grafana --preset grafana --url https://grafana.example.com]

    assert_file "db/seeds.rb" do |seeds|
      assert_match 'client "spa", url: "https://spa.example.com", redirect_uris: ["https://spa.example.com/callback"], scopes: ["openid", "orders"], token_endpoint_auth_method: "none"', seeds
      assert_match 'client "grafana", preset: "grafana", url: "https://grafana.example.com"', seeds
    end
  end

  test "a key with other characters, or no redirect URI and no preset, is refused" do
    assert_match "lower case", capture(:stderr) { run_generator %w[Shop_Web --redirect-uri shop://callback] }
    assert_match "--redirect-uri", capture(:stderr) { run_generator %w[shop-web] }
    assert_no_file "db/seeds.rb"
  end

  test "what the generator writes is a seed the engine applies" do
    run_generator %w[shop-web --redirect-uri shop://callback --public --scopes openid profile]

    capture_io { load File.join(destination_root, "db/seeds.rb") }
    client = Masks::Server::Tenancy.switch(Masks::Server::Tenant.find_by!(subdomain: "app")) do
      Masks::Server::Client.find_by!(client_id: "shop-web")
    end

    assert_equal [ "shop://callback" ], client.redirect_uris
    assert_equal "none", client.token_endpoint_auth_method
    assert_equal "openid profile", client.allowed_scopes
  end
end
