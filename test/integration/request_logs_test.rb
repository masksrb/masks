module Masks
  module Server
    require "test_helper"

    class RequestLogsTest < ActionDispatch::IntegrationTest
      setup { host! host_for(@tenant) }

      def logged(formatter: nil)
        out = StringIO.new
        logger = ActiveSupport::TaggedLogging.logger(out, formatter: formatter)
        held = [ ::Rails.logger, ActionController::Base.logger ]

        ::Rails.logger = ActionController::Base.logger = logger
        yield
        out.string.lines
      ensure
        ::Rails.logger, ActionController::Base.logger = held
      end

      test "each line of a request names its tenant and its route" do
        lines = logged { get "/.well-known/openid-configuration" }
        done = lines.find { |line| line.include?("Completed 200") }

        assert_response :success
        assert_includes done, "[tenant=#{@tenant.subdomain}]"
        assert_includes done, "[route=discovery]"
      end

      test "the JSON format puts the tags in a list beside the message" do
        lines = logged(formatter: JsonLogFormatter.new) { get "/.well-known/openid-configuration" }
        done = lines.map { |line| JSON.parse(line) }.find { |line| line["message"].start_with?("Completed 200") }

        assert_equal "INFO", done["level"]
        assert_includes done["tags"], "tenant=#{@tenant.subdomain}"
        assert_includes done["tags"], "route=discovery"
        assert_match(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z\z/, done["time"])
      end

      test "a tenant switch outside a request tags the lines it logs" do
        lines = logged { Tenancy.switch(@tenant) { ::Rails.logger.info("inside") } && ::Rails.logger.info("outside") }

        assert_equal "[tenant=#{@tenant.subdomain}] inside", lines.first.strip
        assert_equal "outside", lines.last.strip
      end
    end
  end
end
