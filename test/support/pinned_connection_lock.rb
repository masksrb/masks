module Masks
  module Server
    module PinnedConnectionLock
      FIXED_IN = Gem::Version.new("8.1.5")

      def checkout(checkout_timeout = @checkout_timeout)
        while (connection = @pinned_connection)
          lock = connection.lock
          lock.synchronize do
            synchronize do
              if @pinned_connection.equal?(connection) && connection.lock.equal?(lock)
                connection.verify!
                @connections << connection unless @connections.include?(connection)
                return connection
              end
            end
          end
        end

        checkout_and_verify(acquire_connection(checkout_timeout))
      end
    end

    if ActiveRecord.gem_version >= PinnedConnectionLock::FIXED_IN
      raise "Active Record #{ActiveRecord.gem_version} fixes the pinned connection deadlock (rails/rails@141f787348). Delete test/support/pinned_connection_lock.rb."
    end

    ActiveRecord::ConnectionAdapters::ConnectionPool.prepend(PinnedConnectionLock)
  end
end
