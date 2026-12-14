module Masks
  module Server
    class SignupsController < ApplicationController
      include TokenPresented

      rate_limit **Throttle.limits(:signup),
                 by: -> { [ current_tenant.id, claimed_client_id.presence || request.remote_ip ].join(":") },
                 with: Throttle.refused(:signup) {
                   render json: {
                     "error" => "slow_down",
                     "error_description" => "too many signups from this client"
                   }, status: :too_many_requests
                 }

      def create
        client = authenticate_client!

        unless client.signs_up?
          raise Policy::Denied.new("unauthorized_client",
                                   "only an approved client with a secret or key that holds #{Scopes::SIGNUP} signs people up",
                                   status: :forbidden)
        end

        signup = Signup.new(client: client, journey: Journey.new(kind: Journey::SIGN_IN, client: client))
        signup.create!(
          params.permit(*Signup::FIELDS).to_h,
          password: params[:password]&.to_s.then { |held| held unless held.nil? || held.empty? },
          sign_in: params[:sign_in].to_s == "true"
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
    end
  end
end
