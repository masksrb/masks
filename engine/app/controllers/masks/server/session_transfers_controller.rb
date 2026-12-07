module Masks
  module Server
    class SessionTransfersController < ApplicationController
      include TokenPresented

      rate_limit **Throttle.limits(:session_transfer),
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:session_transfer) {
                   render json: {
                     "error" => "slow_down",
                     "error_description" => "too many session transfers from this address"
                   }, status: :too_many_requests
                 }

      def create
        client = authenticate_client!
        refresh = RefreshToken.redeem(params[:refresh_token])

        refuse!("refresh_token is not one this client holds, or it has expired") unless refresh&.client_id == client.id
        refuse!("the sign-in that refresh_token came from has ended") if refresh.session.nil? || !refresh.session.live?
        proven!(refresh)

        transfer = SessionTransfer.from!(refresh, client: client)

        Event.record!(Event::SESSION_TRANSFERRED, actor: refresh.actor, by: nil, client: client, device: refresh.session.device)

        response.headers["Cache-Control"] = "no-store"
        render json: { "session_transfer_token" => transfer.secret, "expires_in" => transfer.expires_in }
      end

      private

        def proven!(refresh)
          return unless refresh.bound?

          proof = Proof.read!(request, url: "#{issuer.url}#{request.path_info}") if Proof.presented?(request)

          unless refresh.bound_to?(proof)
            raise Policy::Denied.new("invalid_dpop_proof", "that refresh_token is held to a key this request does not prove", status: :bad_request)
          end
        rescue Proof::Refused => refusal
          raise Policy::Denied.new("invalid_dpop_proof", refusal.message, status: :bad_request)
        end
    end
  end
end
