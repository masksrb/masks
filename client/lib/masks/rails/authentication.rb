module Masks
  module Rails
    module Authentication
      extend ActiveSupport::Concern
      include Masks::Rails::Privileged

      included do
        helper_method :masked, :masks_login_url if respond_to?(:helper_method)
      end

      STEPPED_UP = "masks_stepped_up".freeze
      STEP_UP_WITHIN = 300

      def masks
        @masks ||= Masks::Rails::Visit.new(request, masks_config)
      end

      def masked
        masks.masked
      end

      # Where to send someone to sign in. +max_age+ asks masks for a sign-in no
      # older than that many seconds; an older one is refused at the callback.
      # +session_transfer_token+ signs the browser in as the person a signup or
      # another app's session transfer named.
      def masks_login_url(**options)
        masks.login_url(**options)
      end

      # Creates the account +signup+ describes and sends the browser into
      # masks with the transfer token, so the person lands on +return_to+
      # signed in. Returns false on a refusal so the form renders again. A
      # JSON request gets the redirect, or the errors by field with 422.
      def masks_sign_up(signup, return_to: nil, sign_in: true)
        if signup.sign_up(masks.session, sign_in: sign_in)
          url = masks_signed_up_url(signup, return_to: return_to)

          request.format.json? ? render(json: { "redirect" => url }) : redirect_to(url)

          return true
        end

        return false unless request.format.json?

        render json: { "errors" => signup.errors.to_hash, "refusals" => signup.refusals }, status: :unprocessable_entity
        true
      end

      # The sign-in path that signs the browser in as the person +signup+ created.
      def masks_signed_up_url(signup, return_to: nil)
        masks_login_url(return_to: return_to, session_transfer_token: signup.session_transfer_token)
      end

      private

        def masks_authorize_session!(wanted)
          unless masks.authenticated?
            masks_refuse
            return false
          end

          wanted.each { |privilege| masked.member!(privilege) }

          missing = wanted.reject { |privilege| (privilege.scopes - masked.scopes).empty? }.map(&:name)
          return true if missing.empty?

          if masks_asked_already?(session.delete(STEPPED_UP), missing)
            raise Masks::Client::Forbidden.new(
              *Masks::Client.failure("no_privilege", missing.join(" and ")),
              scope: missing.flat_map { |name| masks_config.privilege(name).scopes }.join(" ")
            )
          end

          masks_ask_again(missing)
          false
        rescue Masks::Client::Forbidden => e
          masks_error(e.code, e.description, :forbidden)
          false
        end

        def masks_asked_already?(asked, missing)
          asked.is_a?(Hash) && (missing - Array(asked["privileges"])).empty? &&
            asked["at"].to_i > Time.now.to_i - STEP_UP_WITHIN
        end

        def masks_ask_again(missing)
          return_to = request.get? ? request.fullpath : masks.referring_path
          url = masks_login_url(return_to: return_to, privilege: missing)

          session[STEPPED_UP] = { "privileges" => missing, "at" => Time.now.to_i }

          return redirect_to(url) unless masks_wants_json?

          masks_json({ "error" => "privilege_required", "privileges" => missing, "login_url" => url }, :forbidden)
        end

        def masks_refuse
          return masks_refuse_json if masks_wants_json?
          return redirect_to(masks.handshake_path) unless masks.configured?

          redirect_to masks_login_url(return_to: (request.fullpath if request.get?))
        end

        def masks_refuse_json
          masks_json(masks_refusal, :unauthorized)
        end

        def masks_refusal
          unless masks.configured?
            return { "signed_in" => false, "error" => "handshake_required", "handshake_url" => masks.handshake_path }
          end

          { "signed_in" => false, "error" => "login_required",
            "login_url" => masks_login_url(return_to: masks.referring_path) }
        end
    end
  end
end
