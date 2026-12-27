module Masks
  module Server
    class LoginsController < ApplicationController
      POSTED = %w[code state error error_description user SAMLResponse RelayState].freeze
      POSTED_LIMIT = 256.kilobytes
      POSTED_WINDOW = 5.minutes
      UNNAVIGABLE = %w[javascript data vbscript file blob].freeze

      skip_forgery_protection

      rate_limit **Throttle.limits(:attempt), only: :update, if: -> { verifying? },
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:attempt) { too_many("too-many-attempts") }

      rate_limit **Throttle.limits(:account_attempt), only: :update, name: "identifier", if: -> { verifying? },
                 by: -> { [ current_tenant.id, attempted_account ].join(":") },
                 with: Throttle.refused(:account_attempt) { too_many("too-many-attempts-for-account") }

      rate_limit **Throttle.limits(:recovery), only: :update, name: "recovery",
                 if: -> { Login.limit_for(params[:event]) == :sending },
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:recovery) { too_many("too-many-attempts") }

      rate_limit **Throttle.limits(:attempt), only: %i[provider posted_provider], name: "provider",
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:attempt) { too_many("too-many-attempts") }

      before_action :refuse_blocked_agent
      before_action :verify_authenticity_token, except: :posted_provider
      before_action :establish_device, only: %i[update provider]

      def show
        hold_return_to
        ask_for_route_policy
        @login = run
        return leave_login if current_actor && pending.nil? && !@login.stepping_up? && !@login.reauthenticating?

        @login.carry!(flash[:warnings]) if flash[:warnings].present?

        leave_login if @login.settled?
      end

      def update
        login = run(event: params[:event], updates: update_params)

        settle(login) if login.settled? && pending.nil?

        respond_to do |format|
          format.html { resume(login) }
          format.json { render json: serialize(login) }
        end
      end

      def provider
        return link_connection if Linking.pending?(session, callback_params)

        event = LoginStates::Delegation.pending?(login_store, callback_params) ? "delegation:callback" : "provider:callback"
        login = run(event: event, updates: callback_params)

        settle(login) if login.settled? && pending.nil?

        resume(login)
      end

      def posted_provider
        handle = SecureRandom.urlsafe_base64(24)

        ::Rails.cache.write(posted_key(handle), posted_params, expires_in: POSTED_WINDOW)

        redirect_to login_provider_callback_path(params[:key], posted: handle), status: :see_other
      end

      def destroy
        login = run
        login.start_over!
        sign_out

        respond_to do |format|
          format.html { resume(login) }
          format.json { render json: serialize(run) }
        end
      end

      private

        def pending
          return @pending if defined?(@pending)

          @pending = pending_request(resolved_rid)
        end

        def resolved_rid
          @resolved_rid ||= params[:rid].presence ||
            login_store.dig(LoginStates::Provider::HELD, "rid").presence ||
            login_store.dig(LoginStates::Delegation::HELD, "rid").presence
        end

        def callback_params
          @callback_params ||= (params[:posted].present? ? take_posted(params[:posted]) : posted_params)
            .merge("provider" => params[:key].to_s)
        end

        def posted_params
          params.permit(*POSTED).to_h.transform_values { |value| value.to_s[0, POSTED_LIMIT] }
        end

        def take_posted(handle)
          return {} unless Replay.first?("provider-callback", handle, expires_in: POSTED_WINDOW)

          key = posted_key(handle)
          held = ::Rails.cache.read(key)
          ::Rails.cache.delete(key)

          held.is_a?(Hash) ? held.slice(*POSTED) : {}
        end

        def posted_key(handle)
          "provider-callback:#{current_tenant.id}:#{Digest::SHA256.hexdigest(handle.to_s)}"
        end

        def link_connection
          provider = Provider.signing_in.find_by(key: params[:key].to_s)

          connection = Linking.finish!(
            session: session, provider: provider, actor: current_actor, params: callback_params
          )

          redirect_to root_path(anchor: "connections"), notice: t("connections.linked", provider: connection.provider.name)
        rescue Linking::Refused => e
          redirect_to root_path(anchor: "connections"), alert: e.message
        end

        def run(event: nil, updates: {})
          Login.new(
            store: login_store,
            request: pending,
            session: current_session,
            device: current_device,
            rid: resolved_rid,
            event: event,
            updates: updates,
            route_policy: route_policy
          ).update
        end

        def route_policy
          return @route_policy if defined?(@route_policy)

          @route_policy = pending.nil? ? Masks::Routes.policy_named(login_store[Login::ROUTE_POLICY]) : nil
        end

        def ask_for_route_policy
          hold_route_policy if params[:return_to].present?

          return if route_policy.nil? || current_session.nil?

          asking = Login.new(store: login_store, session: current_session, device: current_device)

          case route_policy.session_shortfall(current_session)
          when nil then nil
          when :second_factor then asking.asked?(Login::STEP_UP) || asking.step_up!
          else asking.asked?(Login::REAUTHENTICATE) || asking.reauthenticate!
          end
        end

        def leave_login
          login_store.delete(Login::ROUTE_POLICY)

          redirect_to after_login_path
        end

        def hold_route_policy
          key = Masks::Routes.policy_key_for(request, local_path(params[:return_to]))

          key ? login_store[Login::ROUTE_POLICY] = key : login_store.delete(Login::ROUTE_POLICY)
        end

        def update_params
          params.permit(*Login.permitted_updates).to_h
        end

        def settle(login)
          return unless login.actor

          if login.touched?(:first_factor)
            hold(login.actor, amr: login.amr, policy: login.policy, first_factor: login.first_factored_by,
                              authenticated_at: login.authenticated_at)
            current_session.update!(second_factor_skipped: true) if login.skipped_second_factor?
          elsif login.signed_in? && login.touched?(:second_factor)
            current_session.update!(amr: Array(current_session.amr) | login.amr, second_factor_skipped: false)
          end

          forget_login
        end

        def serialize(login)
          login.as_json.merge("redirectTo" => navigable(next_location(login)))
        end

        def attempted_account
          identifier = login_store["identifier"].to_s.strip.downcase

          (identifier.present? && Actor.locate(identifier)&.id) || login_store["actor_id"].presence || identifier
        end

        def navigable(location)
          scheme = location.to_s.gsub(/[\x00-\x20]/, "")[/\A([a-z][a-z0-9+.-]*):/i, 1]

          location unless scheme && UNNAVIGABLE.include?(scheme.downcase)
        end

        def verifying?
          Login.limit_for(params[:event]) == :verifying
        end

        def resume(login)
          flash[:warnings] = login.carried if login.warnings.any?

          redirect_to next_location(login) || login_path, allow_other_host: true
        end

        def next_location(login)
          return login.redirect_to if login.redirect_to.present?
          return refuse_device(pending) if login.refused? && pending&.device?
          return refuse_saml(pending) if login.refused? && pending&.saml?
          return saml_resume_path(rid: rid_for(pending)) if pending&.saml?
          return refuse_on_masks(pending, login.refusal) if login.refused? && pending && !answerable?(pending)
          return deny(pending, login.refusal.error, login.refusal.description) if login.refused? && pending
          return device_url_for(pending) if pending&.device?
          return authorize_url_for(pending) if pending
          return after_login_path if login.settled?

          nil
        end

        def too_many(warning)
          login = run
          login.warn!(warning)

          respond_to do |format|
            format.html { resume(login) }
            format.json { render json: serialize(login), status: :too_many_requests }
          end
        end

        def after_login_path
          pending = latest_handshake
          return handshake_url_for(pending) if pending

          session.delete(RETURN_TO) || root_path
        end

        def hold_return_to
          held = local_path(params[:return_to])

          session[RETURN_TO] = held if held
        end

        def local_path(value)
          held = value.to_s

          return nil if !held.start_with?("/") || held.start_with?("//") || held.match?(/[\x00-\x20\x7f\\]/)

          uri = URI.parse(held)

          return nil if uri.scheme || uri.host || uri.userinfo

          "#{uri.path}#{"?#{uri.query}" if uri.query}#{"##{uri.fragment}" if uri.fragment}"
        rescue URI::InvalidURIError
          nil
        end
    end
  end
end
