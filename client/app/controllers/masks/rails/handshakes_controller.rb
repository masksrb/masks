module Masks
  module Rails
    class HandshakesController < BaseController
      before_action :require_unconfigured_or_signed_in
      before_action :require_unconfigured_or_manager

      def show
        return begin! unless masks.configured?

        @can_disconnect = masks_config.can_forget?
      end

      def create
        begin!
      end

      def callback
        pending = masks.handshakes.claim(params[:state])

        return stale if pending.nil?

        registration = masks_config.handshake_for(request).complete(returned, state: pending.id)

        masks_config.store!(request, registration)

        redirect_to masks.login_url
      rescue Masks::Client::Error => e
        refuse(e)
      end

      def destroy
        return redirect_to(masks.after_sign_out_path) unless masks.signed_in?
        return redirect_to(masks.handshake_path) unless masks_config.can_forget?

        forget_upstream

        masks_config.forget!(request)
        masks.forget

        redirect_to masks.handshake_path
      rescue Masks::Client::Error => e
        refuse(e)
      end

      private

        def begin!
          pending = masks.handshakes.open
          started = masks_config.handshake_for(request).start(state: pending.id)

          redirect_to started[:url], allow_other_host: true
        rescue Masks::Client::Error => e
          refuse(e)
        end

        def forget_upstream
          masks.registration&.delete
        rescue Masks::Client::Unregistered
          false
        end

        def returned
          params.permit(:initial_access_token, :iss, :state, :error, :error_description).to_h
        end

        def require_unconfigured_or_signed_in
          return unless masks.configured?
          return if masks.signed_in?

          redirect_to masks.after_sign_out_path
        end

        def require_unconfigured_or_manager
          return unless masks.configured?
          return if masks_config.manages?(request, masked)

          refused("forbidden", "only somebody this app lets manage its connection can reconnect or disconnect it",
                  :forbidden)
        end

        def stale
          refused("invalid_state", "that connection request is not one this browser started, or it expired")
        end

        def refuse(error)
          refused(error.try(:code).presence || error.class.name.demodulize.underscore,
                  error.try(:description).presence || error.message)
        end

        def refused(code, description, status = :bad_request)
          @code = code
          @description = description

          render :refused, status: status
        end
    end
  end
end
