module Masks
  module Server
    class SessionTransfer < Token
      Origin = Data.define(:actor, :amr, :first_factored_by, :authenticated_at, :expires_at, :idle_timeout, :bounded,
                           :second_factor_skipped)

      def self.lifetime
        1.minute
      end

      def self.from!(refresh, client:)
        mint!(actor: refresh.actor, client: client, parent: refresh)
      end

      def self.from_signup!(actor:, client:, policy:, amr:, first_factor:)
        mint!(actor: actor, client: client, payload: {
          "signup" => {
            "amr" => amr,
            "first_factor" => first_factor,
            "lifetime" => policy.session_lifetime || Session::LIFETIME.to_i,
            "idle_timeout" => policy.session_idle_timeout,
            "bounded" => policy.bounds_sessions?
          }
        })
      end

      def origin
        signup = held("signup")

        return signed_up(signup) if signup.is_a?(Hash)
        return nil unless session&.live? && session.actor_id == actor_id

        Origin.new(
          actor: session.actor, amr: session.amr, first_factored_by: session.first_factored_by,
          authenticated_at: session.authenticated_at, expires_at: session.expires_at,
          idle_timeout: session.idle_timeout, bounded: session.bounded,
          second_factor_skipped: session.second_factor_skipped
        )
      end

      private

        def signed_up(signup)
          Origin.new(
            actor: actor, amr: Array(signup["amr"]), first_factored_by: signup["first_factor"] || {},
            authenticated_at: created_at, expires_at: created_at + signup["lifetime"].to_i.seconds,
            idle_timeout: signup["idle_timeout"], bounded: signup["bounded"] == true,
            second_factor_skipped: false
          )
        end
    end
  end
end
