require "socket"
require "zlib"

module Masks
  module Server
    class BootTask
      WINDOW = 10.minutes

      Outcome = Struct.new(:name, :host, :value, :done) do
        def done? = done
      end

      class << self
        def once(name, fingerprint: nil)
          key = "masks:boot:#{name}:#{Digest::SHA256.hexdigest(fingerprint.to_s)[0, 16]}"
          host = Socket.gethostname
          outcome = nil

          ActiveRecord::Base.transaction do
            hold(name)
            done_by = ::Rails.cache.read(key)

            if done_by
              outcome = Outcome.new(name, done_by, nil, false)
            else
              value = yield
              ::Rails.cache.write(key, host, expires_in: WINDOW)
              outcome = Outcome.new(name, host, value, true)
            end
          end

          outcome
        ensure
          release(name)
        end

        def hold(name)
          connection = ActiveRecord::Base.connection

          case Dialect.of(connection)
          when :sqlite then connection.materialize_transactions
          when :mysql
            held = connection.select_value("SELECT GET_LOCK(#{connection.quote(lock_name(connection, name))}, #{WINDOW.to_i})")
            raise "masks: another process held the boot lock for #{name} for #{WINDOW.inspect}" unless held.to_i == 1
          else connection.execute("SELECT pg_advisory_xact_lock(#{lock_id(name)})")
          end
        end

        def release(name)
          connection = ActiveRecord::Base.connection

          connection.select_value("SELECT RELEASE_LOCK(#{connection.quote(lock_name(connection, name))})") if MySQL.mysql?(connection)
        end

        def lock_name(connection, name)
          "masks:boot:#{Digest::SHA256.hexdigest("#{connection.current_database}:#{name}")[0, 40]}"
        end

        def lock_id(name)
          Zlib.crc32("masks:boot:#{name}")
        end
      end
    end
  end
end
