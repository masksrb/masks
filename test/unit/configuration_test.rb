module Masks
  module Server
    require "test_helper"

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
