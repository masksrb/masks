module Masks
  module Server
    class RefreshPolicy < Policy
      checks :bound_token_is_proven,
             :reached_organization_admits,
             :token_is_unspent,
             :token_belongs_to_the_client,
             :session_is_live,
             :sign_in_is_recent_enough,
             :actor_is_still_a_member,
             :consent_still_stands,
             :scopes_only_narrow,
             :audience_only_narrows,
             :authorization_details_only_narrow

      delegate :client, :presented, :token, :consent, :proof, :kept_scopes, :held_audience,
               :requested_scopes, :requested_audience, :granted_authorization_details, :reaching, :reached, to: :refresh

      private

        def refresh
          @subject
        end

        def bound_token_is_proven
          return if presented.nil? || !presented.bound? || presented.bound_to?(proof)

          deny!("invalid_dpop_proof", "that grant is held to a key this proof does not carry")
        end

        def token_is_unspent
          return if token

          refresh.replayed!
          deny!("invalid_grant", "that refresh token is not valid or has expired")
        end

        def token_belongs_to_the_client
          deny!("invalid_grant", "that refresh token was issued to another client") if token.client_id != client.id
        end

        def session_is_live
          held = token.session

          return if held.nil? || !held.bounded? || held.live?

          deny!("invalid_grant", "the session that refresh token was issued in has ended")
        end

        def sign_in_is_recent_enough
          return unless token.exhausted?(client.refresh_absolute_lifetime)

          token.revoke_family!
          deny!("invalid_grant", "the sign-in behind that refresh token is older than #{client.name} allows")
        end

        def actor_is_still_a_member
          held = token.organization

          return if held.nil? || held.membership_for(token.actor)

          deny!("invalid_grant", "#{token.actor&.identifier || 'that account'} is no longer a member of #{held.name}")
        end

        def consent_still_stands
          return if token.actor.nil?

          deny!("invalid_grant", "consent for #{client.name} has lapsed or was withdrawn") if consent && !consent.live?
          deny!("invalid_grant", "#{token.actor.identifier} may no longer use #{client.name}") unless client.admits?(token.actor)
        end

        def scopes_only_narrow
          refused = Scopes.refused(kept_scopes, requested_scopes)

          deny!("invalid_scope", "that refresh token does not carry #{refused.join(', ')}") if refused.any?
        end

        def audience_only_narrows
          refused = requested_audience - held_audience - reaching

          deny!("invalid_target", "resource was not authorized: #{refused.join(', ')}") if refused.any?
        end

        def reached_organization_admits
          return if reaching.empty?

          deny!("invalid_target", "one token is for one organization") if reached.nil? || reaching != requested_audience

          unless reached.membership_for(presented.actor)
            deny!("invalid_target", "#{presented.actor&.identifier || 'that account'} is not a member of #{reached.name}")
          end

          return if reached.sign_in_policy.nil? && reached.providers.none?

          deny!("invalid_target", "#{reached.name} has sign-in rules of its own, so sign in at its address")
        end

        def authorization_details_only_narrow
          granted_authorization_details
        rescue AuthorizationDetails::Invalid => e
          deny!("invalid_authorization_details", e.message)
        end
    end
  end
end
