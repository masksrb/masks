module Masks
  module Server
    class HealthController < ActionController::Base
      def self.databases
        [
          ActiveRecord::Base,
          (SolidQueue::Record if Queue.run?),
          (SolidCache::Record if defined?(SolidCache::Store) && Rails.cache.is_a?(SolidCache::Store))
        ].compact
      end

      def show
        self.class.databases.each { |record| record.connection_pool.with_connection { |connection| connection.select_value("SELECT 1") } }

        problem = Queue.worker_problem

        return render(plain: with_checks("down: #{problem}"), status: :service_unavailable) if problem

        render plain: with_checks("up")
      rescue ActiveRecord::ActiveRecordError
        render plain: "down", status: :service_unavailable
      end

      def jobs
        return render(plain: "no jobs run here") unless Queue.run?

        failing = Queue.failing_jobs

        return render(plain: "up") if failing.empty?

        render plain: "failing in the last day: #{failing.sort.join(', ')}", status: :service_unavailable
      rescue ActiveRecord::ActiveRecordError
        render plain: "down", status: :service_unavailable
      end

      private

        def with_checks(line)
          failing = Health.failing_names

          failing.empty? ? line : "#{line}\nfailing checks: #{failing.join(', ')}"
        end
    end
  end
end
