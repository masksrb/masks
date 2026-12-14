module Masks
  module Server
    class SessionTransfer < Token
      def self.lifetime
        1.minute
      end

      def self.from!(refresh, client:)
        mint!(actor: refresh.actor, client: client, parent: refresh)
      end

      def self.from_signup!(session, client:)
        mint!(actor: session.actor, client: client, session: session, payload: { "signup" => true })
      end

      def signup?
        payload.is_a?(Hash) && payload["signup"] == true
      end

      def origin
        session if session&.live? && session.actor_id == actor_id
      end
    end
  end
end
