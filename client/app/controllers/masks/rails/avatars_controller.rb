module Masks
  module Rails
    class AvatarsController < BaseController
      SIZES = [ 32, 64, 128, 256, 512 ].freeze

      def show
        return head :not_found unless masks.signed_in?

        url = photo_url

        return head :not_found if url.nil?

        deliver(
          Masks::Client::HTTP.fetch(
            url, "Authorization" => masks.tokens.authorization, "Accept" => "image/*"
          )
        )
      rescue Masks::Client::Error
        head :bad_gateway
      end

      private

        def photo_url
          held = masked.avatars.photo

          return nil if held.nil?
          return nil unless held.start_with?("#{masks_config.issuer_for(request)}/")

          asked = params[:size].presence

          return held if asked.nil?

          "#{held}?size=#{SIZES.find { |allowed| allowed >= asked.to_i } || SIZES.last}"
        end

        def deliver(answer)
          case answer
          when Net::HTTPRedirection
            target = answer["Location"].to_s

            return head(:not_found) unless target.start_with?("#{masks_config.issuer_for(request)}/")

            redirect_to target, allow_other_host: true
          when Net::HTTPSuccess
            type = answer["Content-Type"].to_s

            return head(:not_found) unless type.start_with?("image/")

            expires_in 5.minutes, public: false
            response.headers["X-Content-Type-Options"] = "nosniff"
            response.headers["Content-Security-Policy"] = "default-src 'none'; sandbox"

            send_data answer.body, type: type, disposition: "inline"
          else
            head :not_found
          end
        end
    end
  end
end
