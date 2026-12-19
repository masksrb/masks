module Masks
  module Server
    require "test_helper"

    class RefreshAuthenticatorsJobTest < ActiveSupport::TestCase
      KEY = "ee882879-721c-4913-9775-3dfcce97072a".freeze

      class FakeStatement
        attr_reader :description, :icon

        def initialize(description) = @description = description

        def icon = nil

        def attestation_root_certificates = nil
      end

      class FakeEntry
        attr_reader :aaguid, :status_reports, :metadata_statement

        def initialize(aaguid, statement)
          @aaguid = aaguid
          @status_reports = []
          @metadata_statement = statement
        end
      end

      class FakeStore
        def table_of_contents
          Struct.new(:entries).new([ FakeEntry.new(KEY, FakeStatement.new("YubiKey 5 Series")) ])
        end
      end

      class RefusingStore
        def table_of_contents = raise(SocketError, "no route to the metadata service")
      end

      test "the schedule reaches the metadata service holding no tenant of its own" do
        assert_nothing_raised { RefreshAuthenticatorsJob.perform_now(store: FakeStore.new) }

        assert_equal "YubiKey 5 Series", Authenticator.describing(KEY).name
      end

      test "a metadata service that cannot be read leaves the schedule to try again tomorrow, and tells the error reporter" do
        reports = []
        subscriber = Object.new
        subscriber.define_singleton_method(:report) { |error, **context| reports << [ error, context ] }
        ::Rails.error.subscribe(subscriber)

        assert_nothing_raised { RefreshAuthenticatorsJob.perform_now(store: RefusingStore.new) }

        assert_equal 1, reports.size
        assert_kind_of Authenticators::Unreachable, reports.first.first
        assert_equal true, reports.first.last[:handled]
        assert_equal "masks", reports.first.last[:source]
      ensure
        ::Rails.error.unsubscribe(subscriber)
      end
    end
  end
end
