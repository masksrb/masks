module Masks
  module Rails
    module Privileged
      extend ActiveSupport::Concern

      included do
        if respond_to?(:rescue_from) && method_defined?(:render)
          rescue_from Masks::Client::Unavailable, with: :masks_unavailable
        end
      end

      class_methods do
        def masked!(*privileges, **options)
          before_action(-> { authorize_masks!(*privileges) }, **options.slice(:only, :except))
        end
      end

      def masks_config
        Masks::Rails.config
      end

      def authorize_masks!(*names)
        privileges = names.flatten.map { |name| masks_config.privilege(name) }

        masks_by_token? ? masks_authorize_token!(privileges) : masks_authorize_session!(privileges)
      end

      private

        def masks_by_token?
          return false unless respond_to?(:masks_authorize_token!, true)
          return true if request.authorization.present? || !respond_to?(:masks_authorize_session!, true)

          masks_tokens.nil?
        end

        def masks_unavailable(error)
          response.headers["Retry-After"] = "5"

          masks_error("temporarily_unavailable", error.description, :service_unavailable,
                      plain: "Signing in is unavailable right now. Try again in a moment.")
        end

        def masks_error(code, description, status, plain: description, **also)
          return masks_json({ "error" => code, "error_description" => description, **also }, status) if masks_wants_json?

          response.headers["Cache-Control"] = "no-store"
          render plain: plain, status: status
        end

        def masks_json(body, status = :ok)
          response.headers["Cache-Control"] = "no-store"

          render json: body, status: status
        end

        def masks_wants_json?
          request.authorization.present? ||
            request.xhr? ||
            request.format.json? ||
            request.content_mime_type&.symbol == :json ||
            !request.format.html?
        end
    end
  end
end
