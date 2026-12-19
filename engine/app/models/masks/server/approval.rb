module Masks
  module Server
    class Approval < Refresh
      attr_reader :asked, :assertion

      def initialize(client:, issuer:, secret:, scope:, assertion:, proof: nil)
        super(client: client, issuer: issuer, secret: secret, proof: proof)

        @asked = Scopes.list(scope)
        @assertion = assertion
      end

      def approved
        @approved ||= presented.actor.permitted_scopes(asked & client.permitted_scopes(asked))
      end

      def kept_scopes
        @approved_scopes ||= Scopes.union(super, approved)
      end

      def given
        @given ||= Consent.live.find_by(actor: presented.actor, client: client)
      end

      def perform!(jkt: nil)
        if presented
          ApprovalPolicy.new(self).call
          given&.update!(scopes: Scopes.union(given.scopes, approved).join(" "))
        end

        super.tap do
          Event.record!(Event::APPROVAL_KEY_USED, actor: token.actor, by: token.actor, client: client, device: token.device, scopes: approved)
        end
      end
    end
  end
end
