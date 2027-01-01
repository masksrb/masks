module Masks
  module Server
    class OrganizationsController < ApplicationController
      include TokenPresented

      rate_limit **Throttle.limits(:organization),
                 by: -> { [ current_tenant.id, claimed_client_id.presence || request.remote_ip ].join(":") },
                 with: Throttle.refused(:organization) {
                   render json: {
                     "error" => "slow_down",
                     "error_description" => "too many organizations from this client"
                   }, status: :too_many_requests
                 }

      def create
        client = authenticate_client!

        unless client.founds_organizations?
          raise Policy::Denied.new("unauthorized_client",
                                   "only an approved client with a secret or key that holds #{Scopes::ORGANIZATIONS} creates organizations",
                                   status: :forbidden)
        end

        founding = Founding.new(client: client, key: params[:key], name: params[:name], owner: params[:owner])
        founding.create!

        response.headers["Cache-Control"] = "no-store"
        render json: founding.as_json, status: :created
      rescue Founding::Refused => refusal
        render json: {
          "error" => "invalid_request",
          "error_description" => "organization refused: #{refusal.message}",
          "refusals" => refusal.refusals
        }, status: :bad_request
      end
    end
  end
end
