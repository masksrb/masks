require_relative "test_helper"
require "rails/generators"
require "rails/generators/test_case"
require "generators/masks/client/install/install_generator"

class InstallGeneratorTest < ::Rails::Generators::TestCase
  tests Masks::Client::Generators::InstallGenerator
  destination File.join(Dir.tmpdir, "masks-client-install-#{SecureRandom.hex(4)}")

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "config"))
    File.write(File.join(destination_root, "config", "routes.rb"),
               "Rails.application.routes.draw do\nend\n")
    File.write(File.join(destination_root, ".gitignore"), "/log/*\n")
  end

  test "installing is one command rather than four manual edits" do
    run_generator

    assert_file "config/initializers/masks_client.rb" do |written|
      assert_match(/Masks::Rails\.configure/, written)
      assert_match(/config\.issuer = ENV\.fetch\("MASKS_ISSUER"/, written)
      assert_match(/config\.after_sign_in/, written)
    end

    assert_file "config/routes.rb", %r{mount Masks::Rails::Engine, at: "/auth"}
  end

  test "the file credentials land in is gitignored, because it holds a secret" do
    run_generator

    assert_file ".gitignore", %r{/config/masks\.json}
  end

  test "an app with no .gitignore gains one, and is still told what is left" do
    FileUtils.rm(File.join(destination_root, ".gitignore"))

    assert_match "/auth/handshake", run_generator
    assert_file ".gitignore", %r{/config/masks\.json}
  end

  test "a resource server gets its identifier written in rather than commented out" do
    run_generator [ "--resource", "https://app.example.com/mcp" ]

    assert_file "config/initializers/masks_client.rb" do |written|
      assert_match(/^  config\.resource = "https:\/\/app\.example\.com\/mcp"$/, written)
      assert_match(/^  config\.resource_scopes = \[\]$/, written)
    end
  end

  test "an app that is not a resource server is not told to pretend it is" do
    run_generator

    assert_file "config/initializers/masks_client.rb" do |written|
      assert_match(/# config\.resource = /, written)
      assert_no_match(/^  config\.resource = /, written)
    end
  end

  test "an app that mounts a masks of its own keeps that initializer" do
    path = File.join(destination_root, "config/initializers/masks.rb")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "held\n")

    run_generator [ "--force" ]

    assert_equal "held\n", File.read(path)
  end

  test "without --resource, it says the handshake needs one" do
    assert_match "The handshake needs it", run_generator
    assert_no_match "The handshake needs it", run_generator([ "--resource", "https://app.example.com", "--force" ])
  end

  test "it stops before it writes anything when masks is already mounted at that path" do
    routes = File.join(destination_root, "config", "routes.rb")
    held = "Rails.application.routes.draw do\n  mount Masks::Server::Engine, at: \"/auth\"\nend\n"
    File.write(routes, held)

    errors = capture(:stderr) { assert_raises(SystemExit) { run_generator } }

    assert_match "already mounts Masks::Server::Engine at /auth", errors
    assert_match "--mount /sign-in", errors
    assert_equal held, File.read(routes)
    assert_no_file "config/initializers/masks_client.rb"

    run_generator [ "--mount", "/sign-in" ]
    assert_file "config/routes.rb", %r{mount Masks::Rails::Engine, at: "/sign-in"}
  end

  test "masks on a subdomain leaves the client's path free" do
    File.write(File.join(destination_root, "config", "routes.rb"),
               "Rails.application.routes.draw do\n  constraints(host: \"auth.example.com\") { mount Masks::Server::Engine, at: \"/\" }\nend\n")

    run_generator [ "--mount", "/" ]

    assert_file "config/routes.rb", %r{mount Masks::Rails::Engine, at: "/"}
  end

  test "the mount point is where the consumer said" do
    run_generator [ "--mount", "/identity" ]

    assert_file "config/routes.rb", %r{at: "/identity"}
  end

  test "what it writes is valid ruby that configures what it claims to" do
    run_generator [ "--resource", "https://app.example.com/mcp" ]

    written = File.read(File.join(destination_root, "config/initializers/masks_client.rb"))

    ENV["MASKS_ISSUER"] = "https://demo.auth.test"
    eval(written) # rubocop:disable Security/Eval

    assert_equal "https://app.example.com/mcp", Masks::Rails.config.resource
    assert_equal "https://demo.auth.test", Masks::Rails.config.issuer_for(nil)
  ensure
    ENV.delete("MASKS_ISSUER")
    Masks::Rails.instance_variable_set(:@config, Masks::Rails::Configuration.new)
  end
end
