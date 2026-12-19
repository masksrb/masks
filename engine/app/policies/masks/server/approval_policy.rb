module Masks
  module Server
    class ApprovalPolicy < Policy
      checks :client_may_approve,
             :token_belongs_to_the_client,
             :bound_token_is_proven,
             :sign_in_still_stands,
             :approving_was_consented_to,
             :scopes_are_asked_for,
             :key_signed_the_approval,
             :scopes_are_held

      delegate :client, :issuer, :secret, :presented, :proof, :asked, :approved, :assertion, :given, to: :subject

      private

        def client_may_approve
          return if client.grants?(ApprovalKey::GRANT_TYPE)

          deny!("unauthorized_client", "this client is not registered for the approval grant")
        end

        def token_belongs_to_the_client
          deny!("invalid_grant", "that refresh token was issued to another client") if presented.client_id != client.id
        end

        def bound_token_is_proven
          return if !presented.bound? || presented.bound_to?(proof)

          deny!("invalid_dpop_proof", "that grant is held to a key this proof does not carry")
        end

        def sign_in_still_stands
          session = presented.session

          if presented.actor.nil? || presented.actor.suspended? || session.nil? || session.revoked_at.present? || !session.complete?
            deny!("invalid_grant", "the sign-in that refresh token came from cannot approve more scopes")
          end
        end

        def approving_was_consented_to
          return if presented.scope_list.include?(Scopes::APPROVE) &&
                    (!client.consent_required? || (given && Scopes.covers?(given.scopes, [ Scopes::APPROVE ])))

          deny!("invalid_grant", "nobody agreed to let #{client.name} approve scopes")
        end

        def scopes_are_asked_for
          deny!("invalid_scope", "scope names what is approved") if asked.empty?

          reserved = asked.select { |scope| scope.start_with?(Scopes::NAMESPACE) }
          deny!("invalid_scope", "#{reserved.join(', ')} is approved only on this server's own page") if reserved.any?
        end

        def key_signed_the_approval
          key = ApprovalKey.for(presented)

          deny!("invalid_grant", "this sign-in holds no approval key") if key.nil?

          ApprovalAssertion.new(assertion, jwk: key.jwk).check!(issuer: issuer, client: client, refresh_token: secret, scopes: asked)
        rescue ApprovalAssertion::Refused => refusal
          deny!("invalid_grant", refusal.message)
        end

        def scopes_are_held
          refused = asked - approved

          deny!("invalid_scope", "this account or app may not have #{refused.join(', ')}") if refused.any?
        end
    end
  end
end
