module Masks
  module Server
    require "test_helper"

    class ReplayTest < ActiveSupport::TestCase
      def first?(id = "jti-1", kind: "assertion", within: "client-1", expires_in: 1.minute, tenant: @tenant)
        within(tenant) { Replay.first?(kind, id, within: within, expires_in: expires_in) }
      end

      test "an id is seen first once, and again only after it expires" do
        assert first?
        assert_not first?

        travel 61.seconds do
          assert first?
          assert_not first?
        end
      end

      test "the kind, the scope, and the tenant each keep their own memory" do
        assert first?
        assert first?(kind: "dpop")
        assert first?(within: "client-2")
        assert first?(within: nil)
        assert first?(tenant: other_tenant)
      end

      test "a stored row holds only a digest of the id" do
        first?("a-secret-jti")

        within { assert_not Replay.where("digest LIKE ?", "%a-secret-jti%").exists? }
      end

      test "the cleanup drops expired ids in every tenant and keeps live ones" do
        first?("old", expires_in: 1.minute)
        first?("fresh", expires_in: 1.hour)
        first?("theirs", expires_in: 1.minute, tenant: other_tenant)

        travel 2.minutes do
          CleanupJob.perform_now

          within { assert_equal 1, Replay.count }
          within(other_tenant) { assert_equal 0, Replay.count }
        end
      end
    end

    class ReplayRaceTest < ActiveSupport::TestCase
      self.use_transactional_tests = false

      teardown do
        Tenancy.switch(@tenant) { Replay.delete_all }
        @tenant.destroy
      end

      test "racing first sightings of one id, each inside a transaction, find exactly one first" do
        gate = Concurrent::CountDownLatch.new(1)

        sightings = 4.times.map do
          Thread.new do
            gate.wait(5)

            ActiveRecord::Base.connection_pool.with_connection do
              Tenancy.switch(@tenant) do
                ApplicationRecord.transaction { Replay.first?("dpop", "jti-raced", within: "key-1", expires_in: 1.minute) }
              end
            end
          end
        end

        gate.count_down

        assert_equal [ false, false, false, true ], sightings.map(&:value).sort_by { |first| first ? 1 : 0 }
      end
    end
  end
end
