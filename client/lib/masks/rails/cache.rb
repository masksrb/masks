module Masks
  module Rails
    class Cache
      CLAIM = 30
      RESULT = 60
      WAIT = 0.05
      PATIENCE = 30
      LOGOUT = 600
      LOGOUT_LEEWAY = 120
      DEPARTURE = 30 * 24 * 3600

      def self.key(*parts)
        "masks:#{OpenSSL::Digest::SHA256.hexdigest(parts.map(&:to_s).join("\0"))}"
      end

      def self.now
        (Time.now.to_f * 1000).to_i
      end

      attr_reader :store

      def initialize(store)
        @store = store
      end

      def first?(key, expires_in:)
        add(self.class.key("proof", key), expires_in)
      end

      def first_logout?(issuer, logout)
        add(self.class.key("logout", issuer, logout.jti), logout_memory(logout))
      end

      def depart!(issuer, logout)
        kind, value = logout.sid.to_s.empty? ? [ "sub", logout.subject ] : [ "sid", logout.sid ]

        kept = begin
          write(self.class.key("departed", issuer, kind, value), self.class.now, expires_in: DEPARTURE)
        rescue Masks::Client::Unavailable
          false
        end

        return if kept

        forgotten { delete(self.class.key("logout", issuer, logout.jti)) }

        raise Masks::Client::Unavailable, "the cache did not keep that logout"
      end

      def departed?(issuer, identity, since:)
        [ [ "sid", identity["sid"] ], [ "sub", identity["sub"] ] ].any? do |kind, value|
          next false if value.to_s.empty?

          at = read(self.class.key("departed", issuer, kind, value))

          at.is_a?(Integer) && at >= since
        end
      end

      def renew(issuer, refresh_token)
        result = self.class.key("refreshed", issuer, refresh_token)
        claim = self.class.key("refreshing", issuer, refresh_token)
        found = opened(result, refresh_token)

        return found if found
        return awaited(result, claim, refresh_token) unless add(claim, CLAIM)

        begin
          held = yield

          forgotten { write(result, sealed(refresh_token, held), expires_in: RESULT) } unless held.outcome == :unreachable

          held
        ensure
          forgotten { delete(claim) }
        end
      end

      private

        def add(key, expires_in)
          return true if write(key, 1, unless_exist: true, expires_in: expires_in)
          return false unless read(key).nil?

          raise Masks::Client::Unavailable, "the cache neither kept that key nor holds it, so it is not answering"
        end

        def read(key)
          reached { store.read(key) }
        end

        def write(key, value, **options)
          reached { store.write(key, value, **options) }
        end

        def delete(key)
          reached { store.delete(key) }
        end

        def reached
          yield
        rescue Masks::Client::Unavailable
          raise
        rescue StandardError => e
          raise Masks::Client::Unavailable, Masks::Client.saying("store_unreachable")
        end

        def forgotten
          yield
        rescue Masks::Client::Unavailable
          nil
        end

        def logout_memory(logout)
          [ LOGOUT, logout.expires_at.to_i - Time.now.to_i + LOGOUT_LEEWAY ].max
        end

        def awaited(result, claim, refresh_token)
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + PATIENCE

          while Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
            sleep WAIT

            found = opened(result, refresh_token)

            return found if found
            return opened(result, refresh_token) || Renewal.unreachable if read(claim).nil?
          end

          Renewal.unreachable
        end

        def encryptor(refresh_token)
          Seal.with(refresh_token, salt: "masks", info: "masks/rails shared refresh")
        end

        def sealed(refresh_token, held)
          encryptor(refresh_token).encrypt_and_sign(JSON.generate(held.to_h))
        end

        def opened(result, refresh_token)
          held = read(result)

          return nil if held.nil?

          Renewal.from_h(JSON.parse(encryptor(refresh_token).decrypt_and_verify(held.to_s)))
        rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, JSON::ParserError
          Renewal.unreachable
        end
    end
  end
end
