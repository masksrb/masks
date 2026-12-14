module Masks
  module Server
    class AuthorizeController < ApplicationController
      include RackOAuth2Endpoint

      skip_forgery_protection only: :show, if: -> { request.post? }

      rescue_from RequestObject::Refused do |refusal|
        refuse(bad_request(:invalid_request_object, refusal.message))
      end

      rate_limit **Throttle.limits(:authorize), only: :show,
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:authorize) { show_error("slow_down", t("authorize.slow_down"), :too_many_requests) }

      rate_limit **Throttle.limits(:access_request), only: :ask,
                 by: -> { [ current_tenant.id, current_actor&.id, refused_request(params[:rid])&.client_id ].join(":") },
                 with: Throttle.refused(:access_request) { redirect_to authorize_refused_path(rid: params[:rid]), alert: t("authorize.error.slow_down") }

      def show
        authorization = Authorization.from_request(request)

        if authorization.request_uri? && authorization.request_object?
          return refuse(bad_request(:invalid_request, "request and request_uri cannot both be sent"))
        end

        if authorization.request_uri?
          return refuse(unsupported_request_uri) unless PushedRequest.urn?(authorization.request_uri)

          pushed = PushedRequest.claim_urn(authorization.request_uri, client: authorization.client)
          return refuse(invalid_request_uri) if pushed.nil?

          authorization = pushed.authorization
        else
          if authorization.request_object?
            authorization = RequestObject.unpack!(authorization, issuer: issuer)
          end

          client = authorization.client
          admitted = admitted?(authorization)

          return refuse(pushing_required) if client&.require_pushed_authorization_requests? && !admitted
          return refuse(signing_required) if client&.require_signed_request_object? && !authorization.signed? && !admitted
        end

        return refuse(bad_request(:invalid_request, "redirect_uri is not a URI")) unless authorization.redirect_uri_parses?

        attempt = validate(authorization)

        return refuse(attempt.error) if attempt.refused?
        return redirect_to(attempt.location, allow_other_host: true) if attempt.answered?

        pending = track_request!(authorization)
        return spent(pending) if pending.consumed?

        transferred!

        login = advance(pending)

        return redirect_to(refuse_on_masks(pending, login.refusal)) if login.refused? && (!answerable?(pending) || askable?(pending, login))
        return answer(deny(pending, login.refusal.error, login.refusal.description)) if login.refused?
        return interaction_required(pending) if login.prompted? && pending.silent?
        return redirect_to(login.redirect_to, allow_other_host: true) if login.redirect_to.present?
        return prompt(login) unless login.settled?

        complete(pending, attempt, login)
      end

      def refused
        pending = refused_request(params[:rid])
        refusal = pending&.refusal

        return show_error("invalid_request", "that sign-in request has expired", :bad_request) if refusal.nil?

        @refused = true
        @asking = asking_for(pending)
        @waiting = @asking && AccessRequest.open.find_by(actor: current_actor, client: @asking)
        @return_to = answerable?(pending) && pending.authorization.redirect_with(
          issuer: issuer, error: refusal["error"], error_description: refusal["description"]
        )
        show_error(refusal["error"], refusal["description"], :forbidden)
      end

      def ask
        pending = refused_request(params[:rid])
        asking = pending && asking_for(pending)

        return show_error("invalid_request", "that sign-in request has expired", :bad_request) if asking.nil?

        AccessRequest.ask!(actor: current_actor, client: asking)

        redirect_to authorize_refused_path(rid: params[:rid]), notice: t("authorize.error.asked")
      end

      private

        def validate(authorization)
          AuthorizeRequest.new(authorization.to_params).run do |req, res|
            req.unsupported_response_type! unless req.response_type == :code

            client = Client.authenticating(req.client_id)
            req.bad_request!(:invalid_client, unknown_client(req.client_id)) if client.nil?
            req.invalid_request!("redirect_uri is required") if req.redirect_uri.blank?

            req.verify_redirect_uri!(client.redirect_uri?(req.redirect_uri) ? [ req.redirect_uri.to_s ] : client.redirect_uris)
            req.verified_redirect_uri = with_issuer(req.verified_redirect_uri)
            res.redirect_uri = req.verified_redirect_uri
            req.verified_redirect_uri = nil unless hears_errors?(client, req.redirect_uri)

            permit(req) { authorization.validate! }
          end
        end

        def unknown_client(client_id)
          if ClientMetadataDocument.url?(client_id)
            "the client metadata document at that client_id could not be fetched or is not one masks accepts"
          else
            "no client is registered with that client_id"
          end
        end

        def permit(req)
          yield
        rescue Policy::Denied => denial
          raise unless denial.redirectable

          req.bad_request!(denial.error.to_sym, denial.description)
        end

        def transferred!
          held = params[:session_transfer_token].presence
          return if held.nil?

          transfer = SessionTransfer.claim(held)
          origin = transfer&.origin
          return if origin.nil?

          begin
            return if current_session || blocked_agent? || current_device&.blocked?

            sign_in(origin.actor, amr: origin.amr, first_factor: origin.first_factored_by,
                                  authenticated_at: origin.authenticated_at)
            current_session.update!(
              expires_at: [ current_session.expires_at, origin.expires_at ].min,
              idle_timeout: origin.idle_timeout,
              bounded: origin.bounded,
              second_factor_skipped: origin.second_factor_skipped
            )
          ensure
            origin.revoke! if transfer.signup?
          end
        end

        def complete(pending, attempt, login)
          claimed = PendingRequest.claim(rid_for(pending))
          return spent(pending) if claimed.nil?

          settle!(login)

          code = claimed.issue_code!(
            actor: current_actor,
            device: current_device,
            session: current_session,
            authenticated_at: current_session&.authenticated_at,
            amr: login.amr.presence || current_session&.amr,
            organization: login.state("organization-choice").selected
          )

          render_rack(attempt.approve!(code.secret))
        end

        def spent(pending)
          answer(deny(pending, "invalid_request", "that sign-in request has already been answered"))
        end

        def interaction_required(pending)
          answer(deny(pending, "interaction_required", "this request cannot be answered without asking the person"))
        end

        def answer(location)
          redirect_to location, allow_other_host: true
        end

        def refuse(error)
          client = Client.authenticating(params[:client_id])
          target = params[:redirect_uri].to_s

          if target.present? && hears_errors?(client, target)
            return redirect_to refusal_uri(target, error), allow_other_host: true
          end

          show_error(error.error.to_s, error.description, error.status)
        end

        def show_error(code, description, status)
          @error_code = code
          @error_description = description

          respond_to do |format|
            format.html { render :error, status: status }
            format.any { render json: { "error" => code, "error_description" => description }, status: status }
          end
        end

        def askable?(pending, login)
          !pending.silent? && login.actor.present? && asking_for(pending, login.actor).present?
        end

        def asking_for(pending, actor = current_actor)
          client = pending.client

          client if actor && client && client.allowed_groups.any? && !client.admits?(actor)
        end

        def admitted?(authorization)
          tracked(REQUESTS).key?(authorization.fingerprint)
        end

        def unsupported_request_uri
          bad_request(:request_uri_not_supported, "request_uri is only supported for a pushed authorization request")
        end

        def invalid_request_uri
          bad_request(:invalid_request_uri, "that request_uri is unknown, has expired, or has already been used")
        end

        def pushing_required
          bad_request(:invalid_request, "this client has to push its authorization request before sending anyone here")
        end

        def signing_required
          bad_request(:invalid_request, "this client has to sign its authorization requests")
        end

        def bad_request(error, description)
          Rack::OAuth2::Server::Authorize::BadRequest.new(error, description)
        end

        def hears_errors?(client, target)
          ours?(target) || (client.present? && client.approved? && client.redirect_uri?(target))
        end

        def refusal_uri(target, error)
          uri = URI.parse(with_issuer(target))
          query = Rack::Utils.parse_query(uri.query)

          query["error"] = error.error.to_s
          query["error_description"] = error.description
          query["state"] = params[:state] if params[:state].present?

          uri.query = Rack::Utils.build_query(query)
          uri.to_s
        end

        def with_issuer(uri)
          parsed = URI.parse(uri.to_s)
          query = Rack::Utils.parse_query(parsed.query)
          query["iss"] = issuer.url
          parsed.query = Rack::Utils.build_query(query)

          parsed.to_s
        end
    end
  end
end
