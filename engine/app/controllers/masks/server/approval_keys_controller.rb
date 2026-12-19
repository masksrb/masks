module Masks
  module Server
    class ApprovalKeysController < ApplicationController
      include TokenPresented

      rate_limit **Throttle.limits(:approval_key),
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:approval_key) {
                   render json: {
                     "error" => "slow_down",
                     "error_description" => "too many approval keys from this address"
                   }, status: :too_many_requests
                 }

      def create
        client = authenticate_client!
        refresh = RefreshToken.redeem(params[:refresh_token])

        refuse!("this client is not registered for the approval grant") unless client.grants?(ApprovalKey::GRANT_TYPE)
        refuse!("refresh_token is not one this client holds, or it has expired") unless refresh&.client_id == client.id
        refuse!("nobody agreed to let this client approve scopes") unless refresh.scope_list.include?(Scopes::APPROVE)
        refuse!("an approval key is added within 15 minutes of signing in") unless recent?(refresh)
        proven!(refresh)

        key = ApprovalKey.enroll!(refresh, signed_key(refresh, client))

        Event.record!(Event::APPROVAL_KEY_ADDED, actor: refresh.actor, by: refresh.actor, client: client, device: refresh.device, key: key.jkt)

        response.headers["Cache-Control"] = "no-store"
        render json: { "key_id" => key.jkt, "expires_in" => key.expires_in }, status: :created
      rescue ApprovalKey::Held => held
        refuse!(held.message)
      rescue ApprovalAssertion::Refused => refusal
        raise Policy::Denied.new("invalid_grant", refusal.message, status: :bad_request)
      end

      private

        def recent?(refresh)
          session = refresh.session

          session.present? && session.live? && session.complete? && session.fresh? && refresh.root.created_at > Session::FRESHNESS.ago
        end

        def signed_key(refresh, client)
          jwk = ApprovalAssertion.key_in(params[:assertion])

          ApprovalAssertion.new(params[:assertion], jwk: jwk)
                           .check!(issuer: issuer, client: client, refresh_token: params[:refresh_token], scopes: [ Scopes::APPROVE ])
          jwk
        end
    end
  end
end
