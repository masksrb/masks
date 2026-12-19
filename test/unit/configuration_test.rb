module Masks
  module Server
    require "test_helper"
    require "tmpdir"

    class ConfigurationTest < ActiveSupport::TestCase
      def validate!(cache_store:, mode: :server, local: false)
        config = Configuration.defaults
        config.mode = mode
        config.database = :masks if mode == :engine

        Configuration.validate!(config, local: local, building: false, cache_store: cache_store)
      end

      def mailer(delivery_method: nil, from: nil)
        ActiveSupport::OrderedOptions.new.tap do |held|
          held.delivery_method = delivery_method
          held.default_options = { from: from } if from
        end
      end

      def validate_mail!(mail_from: nil, mailer: nil)
        config = Configuration.defaults
        config.mode = :engine
        config.database = :masks
        config.mail_from = mail_from
        config.smtp_address = nil

        Configuration.validate!(config, local: false, building: false, cache_store: :solid_cache_store, action_mailer: mailer)
        config
      end

      test "a presets path that is not a folder is refused at boot" do
        config = Configuration.defaults
        config.presets_path = "/nowhere/presets"

        error = assert_raises(RuntimeError) do
          Configuration.validate!(config, local: true, building: false, cache_store: :solid_cache_store)
        end

        assert_match "MASKS_PRESETS_PATH names /nowhere/presets", error.message
      end

      test "a setting the environment leaves unset comes from the credentials, parsed as the variable is" do
        config = Configuration.defaults(credentials: { "mode" => "engine", setup_token: "a-token-kept-in-credentials", ldap_port: 3390,
                                                       release_check: true, smtp_address: "smtp.example.com", smtp_password: "hunter2" })

        assert_equal :engine, config.mode
        assert_equal "a-token-kept-in-credentials", config.setup_token
        assert_equal 3390, config.ldap_port
        assert config.release_check
        assert_equal "hunter2", config.smtp_settings[:password]
      end

      test "an empty credential counts as unset, and a list is joined as the variable would be" do
        config = Configuration.defaults(credentials: { setup_token: "", tenants: %w[demo acme], mail_from: nil })

        assert_nil config.setup_token
        assert_nil config.mail_from
        assert_equal %w[demo acme], config.tenants
      end

      test "a mistyped credential is refused at boot, as the variable is" do
        held = Configuration.credentials_held

        { manage: "flase", pkce_required: "ture" }.each do |key, value|
          Configuration.credentials_held = { key => value }
          error = assert_raises(RuntimeError) { validate!(cache_store: :solid_cache_store) }

          assert_match "MASKS_#{key.upcase} is #{value.inspect}", error.message
        end
      ensure
        Configuration.credentials_held = held
      end

      test "the environment wins over the credentials, and an empty variable counts as unset" do
        held = ENV["MASKS_SETUP_TOKEN"]
        ENV["MASKS_SETUP_TOKEN"] = "a-token-from-the-environment"
        assert_equal "a-token-from-the-environment", Configuration.defaults(credentials: { setup_token: "from-credentials" }).setup_token

        ENV["MASKS_SETUP_TOKEN"] = ""
        assert_equal "from-credentials", Configuration.defaults(credentials: { setup_token: "from-credentials" }).setup_token
        assert_nil Configuration.defaults.setup_token
      ensure
        held ? ENV["MASKS_SETUP_TOKEN"] = held : ENV.delete("MASKS_SETUP_TOKEN")
      end

      test "the masks key of the app's encrypted credentials is what the engine reads at boot" do
        Dir.mktmpdir do |dir|
          content_path = Pathname(dir).join("credentials.yml.enc")
          key_path = Pathname(dir).join("master.key")
          key_path.write(ActiveSupport::EncryptedFile.generate_key)
          ActiveSupport::EncryptedConfiguration.new(config_path: content_path, key_path: key_path, env_key: "MASKS_TEST_UNUSED_KEY",
                                                    raise_if_missing_key: true).write("masks:\n  metrics_token: a-token-kept-in-credentials\nother: 1\n")

          app = Struct.new(:config) do
            def encrypted(path, key_path:) = ::Rails.application.encrypted(path, key_path: key_path)
          end.new(ActiveSupport::OrderedOptions.new.tap { |held| held.credentials = ActiveSupport::InheritableOptions.new(content_path: content_path, key_path: key_path) })

          held = Configuration.credentials_held

          assert_equal({ metrics_token: "a-token-kept-in-credentials" }, Configuration.credentials(app))
          assert_equal "a-token-kept-in-credentials", Configuration.setting("MASKS_METRICS_TOKEN")
          assert_nil Configuration.credentials(app.class.new(ActiveSupport::OrderedOptions.new.tap { |options|
            options.credentials = ActiveSupport::InheritableOptions.new(content_path: Pathname(dir).join("missing.yml.enc"), key_path: key_path)
          }))
        ensure
          Configuration.credentials_held = held
        end
      end

      test "a From without an SMTP server is refused when the app has no mailer either" do
        error = assert_raises(RuntimeError) { validate_mail!(mail_from: "masks@example.invalid", mailer: mailer) }

        assert_match "MASKS_SMTP_ADDRESS", error.message
        assert_match "config.action_mailer.delivery_method", error.message
      end

      test "a From without an SMTP server is accepted when the app's Action Mailer is set up" do
        config = validate_mail!(mail_from: "masks@example.invalid", mailer: mailer(delivery_method: :smtp))

        assert config.host_mailer
        assert_equal "masks@example.invalid", config.mail_from
      end

      test "the app's Action Mailer supplies the From when masks has none" do
        config = validate_mail!(mailer: mailer(delivery_method: :postmark, from: "shop@example.invalid"))

        assert config.host_mailer
        assert_equal "shop@example.invalid", config.mail_from
      end

      test "MASKS_MAIL_FROM wins over the app's default From" do
        config = validate_mail!(mail_from: "masks@example.invalid", mailer: mailer(delivery_method: :smtp, from: "shop@example.invalid"))

        assert_equal "masks@example.invalid", config.mail_from
      end

      test "an app that never set a delivery method is not a mailer" do
        config = validate_mail!(mailer: mailer(from: "shop@example.invalid"))

        refute config.host_mailer
        assert_nil config.mail_from
      end

      test "a cache store that every process keeps to itself is refused outside development" do
        %i[memory_store null_store].each do |store|
          error = assert_raises(RuntimeError) { validate!(cache_store: store) }

          assert_match(/every process keeps to itself/, error.message)
          assert_match(store.inspect, error.message)
        end

        assert_raises(RuntimeError) { validate!(cache_store: [ :memory_store, { size: 64.megabytes } ]) }
        assert_raises(RuntimeError) { validate!(cache_store: :null_store, mode: :engine) }
      end

      test "a shared cache store, or none named, passes" do
        assert_nothing_raised { validate!(cache_store: :solid_cache_store) }
        assert_nothing_raised { validate!(cache_store: [ :redis_cache_store, { url: "redis://cache" } ]) }
        assert_nothing_raised { validate!(cache_store: [ :mem_cache_store, "cache:11211" ]) }
        assert_nothing_raised { validate!(cache_store: nil) }
      end

      test "with manage off, production needs the public address, since no setup screen keeps one" do
        config = Configuration.defaults
        config.manage = false
        config.pin_origin = true

        error = assert_raises(RuntimeError) { Configuration.validate!(config, local: false, building: false) }
        assert_match(/no setup screen/, error.message)

        config.public_origin_template = "https://auth.example.com"
        assert_nothing_raised { Configuration.validate!(config, local: false, building: false) }
      end

      test "development keeps whatever store it has" do
        assert_nothing_raised { validate!(cache_store: :memory_store, local: true) }
      end
    end
  end
end
