module Masks
  module Rails
    class LogoutsController < BaseController
      skip_forgery_protection

      def create
        return refuse("logout_token is required") if params[:logout_token].blank?

        logout = masks_session.logout_token(params[:logout_token])
        issuer = masks_config.issuer_for(request).to_s

        return refuse("that logout token was already used") unless masks_cache.first_logout?(issuer, logout)

        masks_cache.depart!(issuer, logout)
        masks_config.logged_out!(request, logout)

        response.headers["Cache-Control"] = "no-store"
        head :ok
      rescue Masks::Client::InvalidToken, Masks::Rails::Configuration::Unconfigured => e
        refuse(e.description)
      end

      private

        def masks_wants_json? = true

        def refuse(description)
          masks_error("invalid_request", description, :bad_request)
        end
    end
  end
end
