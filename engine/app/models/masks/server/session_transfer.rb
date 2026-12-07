module Masks
  module Server
    class SessionTransfer < Token
      def self.lifetime
        1.minute
      end

      def self.from!(refresh, client:)
        mint!(actor: refresh.actor, client: client, parent: refresh)
      end

      def origin
        session if session&.live? && session.actor_id == actor_id
      end
    end
  end
end
