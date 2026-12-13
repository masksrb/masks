module Masks
  module Server
    class PendingRequest < Token
      include CarriesAuthorization

      def self.lifetime
        1.hour
      end

      def self.answered_is_final?
        true
      end

      def self.open!(authorization)
        mint!(**attributes_for(authorization))
      end

      def fingerprint
        authorization.fingerprint
      end

      def reauthenticate?
        authorization.reauthenticate?
      end

      def multi_factor?
        authorization.multi_factor?
      end

      def consent?
        authorization.consent?
      end

      def silent?
        authorization.silent?
      end

      def max_age
        held("max_age")
      end

      def login_hint
        held("login_hint")
      end

      def refuse!(error, description)
        update!(payload: (payload || {}).merge("refusal" => { "error" => error, "description" => description }))
      end

      def refusal
        held("refusal")
      end

      def issue_code!(actor:, device: nil, session: nil, authenticated_at: nil, amr: nil, organization: nil)
        AuthorizationCode.mint!(
          organization: organization,
          actor: actor,
          device: device,
          session: session,
          parent: self,
          authenticated_at: authenticated_at,
          payload: { "amr" => Array(amr) },
          client: client,
          jkt: jkt,
          scopes: Scopes.join(scopes_for(actor)),
          audience: audience,
          redirect_uri: redirect_uri,
          requested_claims: requested_claims,
          authorization_details: authorization_details,
          nonce: nonce,
          code_challenge: code_challenge,
          code_challenge_method: code_challenge_method
        )
      end

      def issued
        children.find_by(kind: AuthorizationCode.sti_name)
      end
    end
  end
end
