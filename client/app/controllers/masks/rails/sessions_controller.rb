module Masks
  module Rails
    class SessionsController < BaseController
      RESTARTED = "masks_restarted_at".freeze
      RESTART_WITHIN = 60
      SAME_ORIGIN = %w[same-origin none].freeze
      CONFIRMATION_HEADERS = {
        "Cache-Control" => "no-store",
        "X-Content-Type-Options" => "nosniff",
        "X-Frame-Options" => "DENY",
        "Content-Security-Policy" => "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'"
      }.freeze

      before_action :require_this_site, only: :destroy

      def show
        if masks.authenticated?
          masks_json(masked.to_h)
        else
          masks.forget unless masks.configured?
          masks_refuse_json
        end
      end

      def start
        return redirect_to(masks.handshake_path) unless masks.configured?
        return redirect_to(masks.handshake_path) if masks.reconnect!

        pending = masks.requests.open(return_to: Masks::Rails::Visit.local_path(params[:return_to]))
        started = masks.session.start(
          state: pending.id,
          resource: masks_config.resource_for(request),
          scope: (masks_config.scope_for(params[:privilege]) unless masks_config.front_door?(request)),
          max_age: (params[:max_age].to_i if params[:max_age].to_i.positive?),
          organization: Masks::Client::Session.organization_key(params[:organization]) ||
            masks_config.organization_for(request),
          session_transfer_token: params[:session_transfer_token].presence&.to_s,
          login_hint: params[:login_hint].presence&.to_s
        )

        masks.requests.amend(
          pending.id, nonce: started[:nonce], verifier: started[:verifier], max_age: started[:max_age]
        )

        redirect_to started[:url], allow_other_host: true
      end

      def callback
        pending = masks.requests.claim(params[:state])

        return refuse(params[:error], params[:error_description], pending) if params[:error].present? && pending
        return unstarted if params[:error].present?
        return stale if pending.nil?

        tokens = masks.session.complete(
          code: params[:code],
          verifier: pending[:verifier],
          resource: masks_config.resource_for(request)
        )

        identity = begin
          tokens.id_token && masks.session.identity(tokens, nonce: pending[:nonce], max_age: pending[:max_age])
        rescue Masks::Client::InvalidToken => e
          return refuse(e.code, e.description, pending)
        end

        return refuse(*Masks::Client.failure("no_id_token"), pending) if pending[:nonce].present? && identity.nil?

        renew_session
        masks.store(tokens, identity: identity)
        masks_config.signed_in!(request, masked)

        redirect_to pending[:return_to] || masks_config.after_sign_in
      rescue Masks::Client::Unregistered => e
        return redirect_to(masks.handshake_path) if masks.disconnect!

        refuse(e.code, e.description, pending)
      rescue Masks::Client::Error => e
        refuse(e.class.name.demodulize.underscore, e.message, pending)
      end

      def destroy
        revoke_refresh_token
        masks.forget
        reset_session

        upstream = params[:everywhere].present? ? masks.sign_out_upstream : nil

        if masks_wants_json?
          masks_json({ "signed_in" => false, "logout_url" => upstream }.compact)
        else
          redirect_to upstream || masks.after_sign_out_path, allow_other_host: upstream.present?
        end
      end

      def signed_out
        return stale_sign_out if masks.farewells.claim(params[:state].to_s).nil?

        redirect_to masks.after_sign_out_path
      end

      private

        def require_this_site
          from = provenance
          return if from == :this_site

          if from == :elsewhere || request.post? || request.delete?
            return answer("invalid_request", "that request came from another site", :forbidden, failed: "sign-out")
          end

          return answer("invalid_request", "sign out with a POST from this site", :forbidden) if masks_wants_json?

          @action = logout_path(request.query_parameters.slice("everywhere"))
          response.headers.merge!(CONFIRMATION_HEADERS)
          render :confirm, formats: :html
        end

        def provenance
          site = request.headers["Sec-Fetch-Site"].to_s
          sent = request.headers["Origin"].to_s

          return :elsewhere unless site.empty? || SAME_ORIGIN.include?(site)
          return :elsewhere unless sent.empty? || [ request.base_url, own_origin ].include?(sent)

          site.empty? && sent.empty? ? :unproven : :this_site
        end

        def own_origin
          URI.join(masks_config.redirect_uri_for(request), "/").to_s.chomp("/")
        end

        def renew_session
          carried = session.to_hash.slice(Visit::REQUESTS, Visit::HANDSHAKES, Authentication::STEPPED_UP)

          masks.forget
          reset_session
          carried.each { |key, value| session[key] = value }
        end

        def revoke_refresh_token
          held = masks.tokens&.refresh_token

          return if held.nil? || !masks.configured?

          masks.session.revoke(held, hint: "refresh_token")
        rescue Masks::Client::Error
          false
        end

        def stale
          return redirect_to(masks_config.after_sign_in) if masks.authenticated?
          return restart unless masks_wants_json? || restarted_lately?

          answer(
            "invalid_state",
            "that sign-in request is not one this browser started, or it expired",
            :bad_request
          )
        end

        def unstarted
          answer("invalid_state", "masks refused a sign-in that this browser did not start, or one that expired",
                 :bad_request)
        end

        def stale_sign_out
          answer("invalid_state", "that sign-out is not one this browser started, or it expired", :bad_request,
                 failed: "sign-out")
        end

        def restart
          session[RESTARTED] = Time.now.to_i
          redirect_to start_path
        end

        def restarted_lately?
          Time.now.to_i - session[RESTARTED].to_i < RESTART_WITHIN
        end

        def refuse(code, description, pending = nil)
          masks.forget if pending

          answer(code, description, :bad_request)
        end

        def answer(code, description, status, failed: "sign-in")
          masks_error(code, description, status, plain: "#{failed} failed — #{code}: #{description}")
        end
    end
  end
end
