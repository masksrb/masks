module Masks
  module Server
    class ApplicationController < ActionController::Base
      include HoldsLogin

      protect_from_forgery with: :exception

      REQUESTS = "requests".freeze
      HANDSHAKES = "handshakes".freeze
      RETURN_TO = "masks_return_to".freeze
      TRACKED = 5
      UI_LOCALES = "masks_ui_locales".freeze

      content_security_policy do |policy|
        captcha = Captcha.hosts_for(Current.tenant)

        policy.default_src :self
        policy.base_uri :none
        policy.object_src :none
        policy.frame_ancestors :none
        policy.frame_src :self, *captcha[:frame]
        policy.script_src :self, *captcha[:script]
        policy.style_src :self, :unsafe_inline, *captcha[:style]
        policy.img_src :self, :data, *captcha[:image]
        policy.font_src :self, :data
        policy.connect_src(*([ :self ] + (::Rails.env.development? ? %i[ws wss http] : []) + captcha[:connect]))
      end

      SESSION_TENANT = "tenant".freeze
      UNWRITTEN = [ SESSION_TENANT, "session_id" ].freeze

      prepend_around_action :keep_session_in_tenant
      around_action :in_locale
      before_action :withhold_referrer
      before_action :refuse_blocked_device

      helper_method :current_actor, :current_tenant, :current_device, :hid_for, :themed_client

      rescue_from Policy::Denied, with: :policy_denied

      def translate(key, **options)
        if key.to_s.start_with?(".")
          path = controller_path.delete_prefix("masks/server/").tr("/", ".")
          options[:default] = [ :"#{path}#{key}", *options[:default] ]
          key = "#{path}.#{action_name}#{key}"
        end

        super(key, **options)
      end
      alias t translate

      private

        def keep_session_in_tenant
          tenant = current_tenant&.uuid
          held = session[SESSION_TENANT]

          start_session_over(unmarked: held.nil?) if tenant && (held ? held != tenant : session_written?)

          yield
        ensure
          session[SESSION_TENANT] = tenant if tenant && session_written?
        end

        def start_session_over(unmarked:)
          token = session[:_csrf_token] if unmarked

          reset_session
          session[:_csrf_token] = token if token
        end

        def session_written?
          (session.keys - UNWRITTEN).any?
        end

        def process_action(...)
          LogTags.with("route=#{RequestMetrics.route(self.class.name)}") { super }
        end

        def current_tenant
          Current.tenant
        end

        def no_store!
          response.headers["Cache-Control"] = "no-store"
          response.headers["Pragma"] = "no-cache"
        end

        def themed_client
          @login&.client
        end

        def withhold_referrer
          response.headers["Referrer-Policy"] = "same-origin"
        end

        def in_locale
          session[UI_LOCALES] = params[:ui_locales].to_s[0, 100] if params[:ui_locales].present?
          locale = Locales.negotiate(request.headers["Accept-Language"], asked: session[UI_LOCALES])

          I18n.with_locale(locale) { yield }

          response.headers["Content-Language"] = Locales.tag(locale)
          response.headers["Vary"] =
            [ response.headers["Vary"].presence, "Accept-Language" ].compact.join(", ")
        end

        def issuer
          @issuer ||= Issuer.new(current_tenant, Current.origin)
        end

        def current_session
          return @current_session if defined?(@current_session)

          @current_session = Session.resume(cookies.encrypted[:masks_session],
                                            device_public_id: cookies.signed[Device::COOKIE].presence)
        end

        def current_actor
          current_session&.actor
        end

        def current_device
          return @current_device if defined?(@current_device)

          held = cookies.signed[Device::COOKIE].presence

          @current_device = held && recognize(held)
        end

        def establish_device
          return refuse_blocked_agent if blocked_agent?

          @current_device = recognize(cookies.signed[Device::COOKIE].presence)
        end

        def blocked_agent?
          current_tenant&.refuses?(request.user_agent)
        end

        def refuse_blocked_agent
          return unless blocked_agent?

          refuse_request(:agent, t("devices.refused_agent"))
        end

        def refuse_blocked_device
          return unless current_device&.blocked?

          refuse_request(:device, t("devices.blocked"), device: current_device)
        end

        def refuse_request(refusal, said, device: nil)
          return render plain: said, status: :forbidden unless request.format.html?

          @refusal = refusal
          @device_label = device&.label

          render "masks/server/refusals/show", status: :forbidden
        end

        def recognize(public_id)
          device = Device.identify(
            public_id,
            user_agent: request.user_agent,
            ip_address: request.remote_ip
          )

          cookies.signed[Device::COOKIE] = {
            value: device.public_id,
            expires: Device::LIFETIME.from_now,
            httponly: true,
            same_site: :lax,
            secure: request.ssl?
          }

          Current.device = device
        end

        def sign_in(actor, amr: [], policy: nil, first_factor: {}, authenticated_at: nil)
          carried = session.to_hash.slice(REQUESTS, HANDSHAKES, "login", RETURN_TO)
          reset_session
          carried.each { |key, value| session[key] = value }

          device = establish_device

          record = Session.start!(
            actor: actor,
            device: device,
            user_agent: request.user_agent,
            ip_address: request.remote_ip,
            amr: amr,
            policy: policy,
            first_factor: first_factor,
            authenticated_at: authenticated_at
          )

          cookies.encrypted[:masks_session] = {
            value: record.secret,
            expires: record.expires_at,
            httponly: true,
            same_site: :lax,
            secure: request.ssl?
          }

          actor.update!(last_login_at: Time.current)

          Event.record!(Event::SESSION_STARTED, actor: actor, device: device, amr: amr.presence)

          @current_session = record
        end

        def sign_out
          ended = current_session

          ended&.revoke!
          cookies.delete(:masks_session)
          @current_session = nil

          Event.record!(Event::SESSION_ENDED, actor: ended.actor) if ended
        end

        def reauthenticated!(anchor, notice, back: root_path(anchor: anchor))
          return true if current_session.fresh?

          Login.new(store: login_store, session: current_session, device: current_device).reauthenticate!
          keep_login
          redirect_to login_path(return_to: back), notice: notice
          false
        end

        def tracked(key)
          session[key] ||= {}
        end

        def track!(key, model, subject)
          held = tracked(key)[subject.fingerprint]
          existing = held && model.spent(held)

          return existing if existing&.live?
          return existing if existing&.consumed? && model.answered_is_final?

          opened = model.open!(subject)
          session[key] = tracked(key).merge(subject.fingerprint => opened.secret).to_a.last(TRACKED).to_h

          opened
        end

        def id_for(key, pending)
          tracked(key)[pending.fingerprint] || pending.secret
        end

        def pending_for(key, model, id)
          return nil if id.blank?
          return nil unless tracked(key).value?(id)

          model.redeem(id)
        end

        def track_request!(authorization)
          track!(REQUESTS, PendingRequest, authorization)
        end

        def rid_for(pending)
          id_for(REQUESTS, pending)
        end

        def pending_request(rid)
          pending_for(REQUESTS, PendingRequest, rid)
        end

        def track_handshake!(handshake)
          track!(HANDSHAKES, PendingHandshake, handshake)
        end

        def hid_for(pending)
          id_for(HANDSHAKES, pending)
        end

        def pending_handshake(hid)
          pending_for(HANDSHAKES, PendingHandshake, hid)
        end

        def latest_handshake
          held = tracked(HANDSHAKES).values.last

          held && PendingHandshake.redeem(held)
        end

        def handshake_url_for(pending)
          "#{handshake_path}?#{URI.encode_www_form(pending.handshake.query_pairs)}"
        end

        def deny(pending, error, description)
          PendingRequest.claim(rid_for(pending))

          pending.authorization.redirect_with(
            issuer: issuer, error: error, error_description: description
          )
        end

        def answerable?(pending)
          authorization = pending.authorization

          authorization.client&.approved? || ours?(authorization.redirect_uri)
        end

        def refuse_on_masks(pending, refusal)
          pending.refuse!(refusal.error, refusal.description)
          PendingRequest.claim(rid_for(pending))

          authorize_refused_path(rid: rid_for(pending))
        end

        def refused_request(rid)
          return nil if rid.blank? || !tracked(REQUESTS).value?(rid)

          PendingRequest.spent(rid)&.then { |held| held if held.consumed? }
        end

        def ours?(target)
          here = URI.parse(issuer.url)
          there = URI.parse(target.to_s)

          there.scheme == here.scheme && there.host == here.host && there.port == here.port
        rescue URI::InvalidURIError
          false
        end

        def authorize_url_for(pending)
          "#{authorize_path}?#{URI.encode_www_form(pending.authorization.query_pairs)}"
        end

        def device_url_for(pending)
          device_verification_path(user_code: UserCodes.spaced(pending.held("user_code")))
        end

        def refuse_device(pending, grant = DeviceGrant.awaiting(pending.held("user_code")))
          PendingRequest.claim(rid_for(pending))
          grant&.refuse!(by: current_actor)

          device_verification_path(refused: DeviceVerificationsController::DECLINED)
        end

        def refuse_saml(pending)
          PendingRequest.claim(rid_for(pending))

          saml_refused_path(rid: rid_for(pending))
        end

        def advance(pending)
          Login.new(
            store: login_store,
            request: pending,
            session: current_session,
            device: current_device,
            rid: rid_for(pending)
          ).update
        end

        def prompt(login)
          @login = login

          render template: "masks/server/logins/show"
        end

        def settle!(login)
          hold(login.actor, amr: login.amr, policy: login.policy, first_factor: login.first_factored_by,
                            authenticated_at: login.authenticated_at)
          forget_login
        end

        def hold(actor, amr: [], policy: nil, first_factor: {}, authenticated_at: nil)
          return if actor.nil?

          if current_session&.actor_id == actor.id
            current_session.first_factored!(first_factor, at: authenticated_at)
            gained = Array(amr) - Array(current_session.amr)
            current_session.update!(amr: Array(current_session.amr) | gained, second_factor_skipped: false) if gained.include?(Issuer::MULTI_FACTOR)

            return current_session
          end

          sign_out if current_session

          sign_in(actor, amr: amr, policy: policy, first_factor: first_factor, authenticated_at: authenticated_at)
        end

        def policy_denied(denial)
          render json: denial.to_h, status: denial.status
        end
    end
  end
end
