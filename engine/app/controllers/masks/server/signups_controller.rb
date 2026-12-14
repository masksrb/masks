module Masks
  module Server
    class SignupsController < ApplicationController
      include TokenPresented

      rate_limit **Throttle.limits(:signup),
                 by: -> { [ current_tenant.id, signup_caller ].join(":") },
                 with: Throttle.refused(:signup) {
                   render json: {
                     "error" => "slow_down",
                     "error_description" => "too many signups from this client"
                   }, status: :too_many_requests
                 }

      def create
        client = authenticate_client!

        if client.public?
          raise Policy::Denied.new("unauthorized_client", "a public client cannot sign people up", status: :forbidden)
        end

        unless client.unattended_scopes.include?(Scopes::SIGNUP)
          raise Policy::Denied.new("unauthorized_client", "this client does not hold #{Scopes::SIGNUP}", status: :forbidden)
        end

        signup = Signup.new(client: client, journey: Journey.new(kind: Journey::SIGN_IN, client: client))
        signup.create!(
          params.permit(*Signup::FIELDS).to_h,
          password: params[:password].presence&.to_s,
          sign_in: ActiveModel::Type::Boolean.new.cast(params[:sign_in]) == true
        )

        response.headers["Cache-Control"] = "no-store"
        render json: signup.as_json, status: :created
      rescue Signup::Refused => refusal
        render json: {
          "error" => "invalid_request",
          "error_description" => "signup refused: #{refusal.message}",
          "refusals" => refusal.refusals
        }, status: :bad_request
      end

      private

        def signup_caller
          named = params[:client_id].presence

          if named.nil? && ActionController::HttpAuthentication::Basic.has_basic_credentials?(request)
            named = ActionController::HttpAuthentication::Basic.user_name_and_password(request).first.presence
          end

          named ? "client:#{named}" : "ip:#{request.remote_ip}"
        end
    end
  end
end
