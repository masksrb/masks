module Masks
  module Server
    class ApprovalKey < Token
      GRANT_TYPE = "urn:masks:params:oauth:grant-type:approval".freeze

      class Held < StandardError; end

      class << self
        def enroll!(refresh, jwk)
          refresh.with_lock do
            raise Held, "this sign-in already holds an approval key" if held_by(refresh).exists?

            mint!(
              actor: refresh.actor, client: refresh.client, parent: refresh, jkt: Proof.thumbprint(jwk),
              payload: { "jwk" => jwk }, expires_at: refresh.root.created_at + refresh.client.refresh_absolute_lifetime
            )
          end
        end

        def for(refresh)
          held_by(refresh).order(:id).last
        end

        private

          def held_by(refresh)
            live.where(actor_id: refresh.actor_id, client_id: refresh.client_id, root_id: refresh.root_id || refresh.id)
          end
      end

      def jwk
        held("jwk")
      end
    end
  end
end
