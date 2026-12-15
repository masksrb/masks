module Masks
  module Server
    require "test_helper"

    class RequestMetricsTest < ActiveSupport::TestCase
      setup do
        @dir = Dir.mktmpdir("masks-metrics-test")
        @first = RequestMetrics.new.tap { |collector| collector.share(@dir) }
        @second = RequestMetrics.new.tap { |collector| collector.share(@dir) }
      end

      teardown { FileUtils.rm_rf(@dir) }

      def answered(collector, controller, status: 200, seconds: 0.01)
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        event = ActiveSupport::Notifications::Event.new(
          RequestMetrics::EVENT, now - seconds, now, SecureRandom.hex(4), { controller: controller, status: status }
        )

        collector.record(event)
      end

      def total(collector, route, status)
        collector.to_s[/^masks_requests_total\{route="#{route}",status="#{status}"\} (\d+)$/, 1].to_i
      end

      test "each worker's answers add up in whichever worker is scraped" do
        2.times { answered(@first, "Masks::Server::TokensController") }
        3.times { answered(@second, "Masks::Server::TokensController") }
        answered(@second, "Masks::Server::TokensController", status: 401)

        assert_equal 5, total(@first, "token", "2xx")
        assert_equal 5, total(@second, "token", "2xx")
        assert_equal 1, total(@first, "token", "4xx")
        assert_match %(masks_request_seconds_count{route="token"} 6), @first.to_s
      end

      test "a scrape never reads lower than the one before it, from any worker" do
        answered(@first, "Masks::Server::TokensController")
        seen = total(@first, "token", "2xx")
        4.times { answered(@first, "Masks::Server::TokensController") }

        assert_operator total(@first, "token", "2xx"), :>=, seen
        assert_operator total(@second, "token", "2xx"), :>=, total(@first, "token", "2xx")
      end

      test "a worker that has stopped still counts" do
        answered(@first, "Masks::Server::TokensController")
        @first.to_s
        @first = nil

        assert_equal 1, total(@second, "token", "2xx")
      end

      test "one process alone keeps its numbers in memory" do
        alone = RequestMetrics.new
        answered(alone, "Masks::Server::TokensController")

        assert_equal 1, total(alone, "token", "2xx")
        assert_empty Dir.children(@dir)
      end
    end
  end
end
