module Masks
  module Server
    class RegistrationsController < ApplicationController
      skip_forgery_protection

      rate_limit **Throttle.limits(:registration), only: :create,
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:registration) {
                   render json: {
                     "error" => "too_many_requests",
                     "error_description" => "too many registrations from this address"
                   }, status: :too_many_requests
                 }

      before_action :no_store!
      before_action :require_registration_token, except: :create
      before_action :refuse_enrolled, only: :update

      def create
        return redeem if bearer.present?
        return refused unless current_tenant.registers?

        client = Client.register!(body)

        Event.record!(Event::CLIENT_REGISTERED, client: client, name: client.name, dynamic: true)

        render json: issued(client), status: :created
      rescue ActiveRecord::RecordInvalid => e
        invalid_metadata(e.record.errors.full_messages.join("; "))
      rescue Client::ScopesUnavailable, Client::EnrollmentRefused => e
        invalid_metadata(e.message)
      end

      def show
        render json: @client.metadata.merge("registration_client_uri" => registration_uri(@client))
      end

      def update
        @client.update!(described.merge(scope_updates))

        Event.record!(Event::CLIENT_UPDATED, client: @client, name: @client.name, dynamic: true)

        render json: @client.metadata.merge("registration_client_uri" => registration_uri(@client))
      rescue ActiveRecord::RecordInvalid => e
        invalid_metadata(e.record.errors.full_messages.join("; "))
      rescue Client::ScopesUnavailable => e
        invalid_metadata(e.message)
      end

      def destroy
        return unenroll if @client.enrolled?

        @client.update!(archived_at: Time.current)

        Event.record!(Event::CLIENT_ARCHIVED, client: @client, name: @client.name)

        head :no_content
      end

      private

        def unenroll
          revoked = @client.unenroll!

          Event.record!(Event::CLIENT_UNENROLLED, client: @client, name: @client.name,
                                                  enrolled_by: @client.enrolled_by&.client_id, revoked: revoked)

          head :no_content
        end

        def refuse_enrolled
          return unless @client.enrolled?

          render json: {
            "error" => "access_denied",
            "error_description" => "an enrolled machine is changed only by the app that enrolled it"
          }, status: :forbidden
        end

        def redeem
          return enrolled(@enrolled) if (@enrolled = EnrollmentToken.redeem!(bearer, body))

          token = InitialAccessToken.claim(bearer)

          return unauthorized("that initial access token is not valid or has expired") if token&.client.nil?

          render json: issued(token.issue!), status: :created
        end

        def enrolled(client)
          Event.record!(Event::CLIENT_ENROLLED, client: client, name: client.name,
                                                enrolled_by: client.enrolled_by.client_id)

          render json: issued(client), status: :created
        end

        def bearer
          request.authorization.to_s[/\ABearer (\S+)\z/, 1]
        end

        def body
          @body ||= begin
            parsed = JSON.parse(request.raw_post.presence || "{}")
            parsed.is_a?(Hash) ? parsed.symbolize_keys : {}
          rescue JSON::ParserError
            {}
          end
        end

        def described
          held = Client.metadata_attributes(body)

          @client.approved? ? held.except(*Client::APPROVED) : held
        end

        def scope_updates
          return {} if body[:scope].blank? || @client.approved?

          { allowed_scopes: Scopes.join(Client.bounded(body[:scope]) - unopened) }
        end

        def unopened
          return [] if current_tenant.registers? || @client.scope_list.include?(Scopes::APPROVE)

          [ Scopes::APPROVE ]
        end

        def refused
          render json: {
            "error" => "access_denied",
            "error_description" => "dynamic registration is off here, and a manager adds every client"
          }, status: :forbidden
        end

        def invalid_metadata(description)
          render json: {
            "error" => "invalid_client_metadata",
            "error_description" => description
          }, status: :bad_request
        end

        def ask_for_token
          response.headers["WWW-Authenticate"] = %(Bearer realm="#{issuer.url}")

          head :unauthorized
        end

        def issued(client)
          client.metadata.merge(
            "client_secret" => client.secret,
            "client_secret_expires_at" => client.secret_expires_at&.to_i || 0,
            "registration_access_token" => client.registration_token,
            "registration_client_uri" => registration_uri(client)
          ).compact
        end

        def registration_uri(client)
          "#{issuer.url}/register/#{client.client_id}"
        end

        def require_registration_token
          @client = Client.by_registration_token(bearer)

          return if @client && @client.client_id == params[:client_id]

          unauthorized("a registration access token is required")
        end

        def unauthorized(description)
          return ask_for_token if bearer.blank?

          response.headers["WWW-Authenticate"] = %(Bearer realm="#{issuer.url}", error="invalid_token")

          render json: {
            "error" => "invalid_token",
            "error_description" => description
          }, status: :unauthorized
        end
    end
  end
end
