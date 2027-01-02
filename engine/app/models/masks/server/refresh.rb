module Masks
  module Server
    class Refresh
      attr_reader :client, :issuer, :secret, :proof, :requested_scopes, :requested_audience

      def initialize(client:, issuer:, secret:, scope: nil, resource: nil, authorization_details: nil, proof: nil)
        @client = client
        @issuer = issuer
        @secret = secret
        @requested_scopes = Scopes.list(scope)
        @requested_audience = Array(resource)
        @authorization_details_value = authorization_details
        @proof = proof
      end

      def presented
        return @presented if defined?(@presented)

        @presented = RefreshToken.redeem(secret)
      end

      def token
        return @token if defined?(@token)

        @token = RefreshToken.claim(secret)
      end

      def consent
        return @consent if defined?(@consent)

        @consent = token.actor && Consent.find_by(actor: token.actor, client: client)
      end

      def kept_scopes
        @kept_scopes ||= begin
          held = token.scope_list & client.permitted_scopes(token.scope_list)

          token.actor ? held & token.actor.permitted_scopes(held) : held
        end
      end

      def held_audience
        token.audience.presence || [ client.client_id ]
      end

      def reaching
        @reaching ||= begin
          held = presented&.audience.presence

          if held.nil? || presented.organization || presented.client_id != client.id
            []
          else
            (requested_audience - held).select { |value| Addressing.reached(held, value) }
          end
        end
      end

      def reached
        return @reached if defined?(@reached)

        found = reaching.filter_map { |value| Addressing.reached(presented.audience, value) }.uniq

        @reached = found.one? ? found.first : nil
      end

      def granted_authorization_details
        return @granted_authorization_details if defined?(@granted_authorization_details)

        @granted_authorization_details =
          AuthorizationDetails.narrow!(@authorization_details_value, token.authorization_details)&.as_json || token.authorization_details
      end

      def perform!(jkt: nil)
        RefreshPolicy.new(self).call

        Current.organization = reached || token.organization
        held = token.bound? ? token.jkt : jkt

        [ issue!(held), rotate!(held) ]
      end

      def replayed!
        spent = RefreshToken.spent(secret)

        return if spent.nil? || !spent.consumed?

        revoked = spent.revoke_family!

        Event.record!(
          Event::REFRESH_REUSED,
          actor: spent.actor, by: nil, client: client,
          issued_to: spent.client&.client_id, revoked: revoked
        )
      end

      private

        def issue!(jkt)
          AccessToken.issue!(
            issuer: issuer, actor: token.actor, client: client,
            scopes: requested_scopes.presence || kept_scopes,
            audience: requested_audience.presence || held_audience,
            parent: token, jkt: jkt, authorization_details: granted_authorization_details, organization: reached
          )
        end

        def rotate!(jkt)
          RefreshToken.mint!(
            actor: token.actor, client: client, parent: token,
            scopes: Scopes.join(kept_scopes), audience: token.audience, jkt: jkt,
            authorization_details: token.authorization_details,
            expires_at: client.refresh_lifetime.from_now
          )
        end
    end
  end
end
