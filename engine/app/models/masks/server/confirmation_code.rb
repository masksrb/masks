module Masks
  module Server
    class ConfirmationCode < Token
      DIGITS = 6
      ATTEMPTS = 5
      RESEND_AFTER = 30.seconds

      EMAIL = "email".freeze
      PHONE = "phone".freeze
      INBOX = "inbox".freeze

      WINDOW = 15.minutes
      INBOX_PER_IP = 4

      class << self
        def lifetime
          10.minutes
        end

        def open!(actor:, channel:, address:)
          where(actor_id: actor.id).live.where(Dialect.field_is("payload", "channel"), channel).update_all(consumed_at: Time.current)

          mint_code!(actor: actor, channel: channel, address: address)
        end

        def open_inbox!(address:, ip: nil)
          inbox.where(Dialect.field_is("payload", "address"), address).live.update_all(consumed_at: Time.current)

          mint_code!(actor: nil, channel: INBOX, address: address, ip: ip)
        end

        def inbox_crowded?(address:, ip: nil)
          recent = inbox.where(created_at: WINDOW.ago..)
          limit = Throttle.limit(:recovery)

          recent.where(Dialect.field_is("payload", "address"), address).count >= limit ||
            (ip.present? && recent.where(Dialect.field_is("payload", "ip"), ip).count >= limit * INBOX_PER_IP)
        end

        def crowded?(actor:, channel:)
          where(actor_id: actor.id, created_at: WINDOW.ago..)
            .where(Dialect.field_is("payload", "channel"), channel)
            .count >= Throttle.limit(:recovery)
        end

        def inbox
          where(actor_id: nil).where(Dialect.field_is("payload", "channel"), INBOX)
        end

        def digest(salt, code)
          OpenSSL::HMAC.hexdigest("SHA256", salt.to_s, code.to_s)
        end

        def generate
          code = SecureRandom.random_number(10**DIGITS).to_s.rjust(DIGITS, "0")
          salt = SecureRandom.hex(16)

          [ code, { "salt" => salt, "digest" => digest(salt, code) } ]
        end

        def matches?(held, code)
          entered = code.to_s.delete("^0-9")

          entered.length == DIGITS &&
            ActiveSupport::SecurityUtils.secure_compare(digest(held["salt"], entered), held["digest"].to_s)
        end

        private

          def mint_code!(actor:, channel:, address:, ip: nil)
            code, secret = generate

            token = mint!(
              actor: actor,
              payload: { "channel" => channel, "address" => address, **secret, "attempts" => 0, "ip" => ip }.compact
            )

            [ token, code ]
          end
      end

      def channel
        held("channel")
      end

      def address
        held("address")
      end

      def resendable?
        created_at <= RESEND_AFTER.ago
      end

      def verify(code)
        matched = self.class.matches?(payload, code)

        with_lock do
          next false unless live?

          attempts = held("attempts").to_i + 1
          spent = matched || attempts >= ATTEMPTS

          update!(payload: payload.merge("attempts" => attempts), consumed_at: spent ? Time.current : nil)

          matched
        end
      end
    end
  end
end
