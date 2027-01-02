module Masks
  module Server
    class UserinfoController < ApplicationController
      include RackOAuth2Endpoint
      include ResourceToken

      skip_forgery_protection

      def show
        with_access_token(scope: Scopes::OPENID) do |token|
          actor = token.actor

          next refuse_token("that token has no subject") if actor.nil?

          claims = actor.claims(
            token.scopes,
            requested: token.requested_claims,
            origin: issuer.url,
            subject: issuer.subject_for(actor, token.client)
          )
          standard = OpenIDConnect::ResponseObject::UserInfo.new(claims.symbolize_keys).as_json

          render json: actor.released_to(token.client).compact.merge(standard).merge(claims.slice(Actor::AVATARS_CLAIM, Actor::IDENTITIES_CLAIM, Actor::ORGANIZATIONS_CLAIM,
                                                Actor::GROUPS_CLAIM, Actor::INVITATIONS_CLAIM))
                               .merge({ Organization::CLAIM => token.organization_claim }.compact)
        end
      end
    end
  end
end
