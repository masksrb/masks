module Masks
  module Server
    class MetricsController < ActionController::Base
      rate_limit to: 30, within: 1.minute, by: -> { request.remote_ip }, with: -> { head :too_many_requests }

      def show
        expected = Configuration.setting("MASKS_METRICS_TOKEN").to_s
        return head(:not_found) if expected.empty?

        scheme, given = request.authorization.to_s.split(" ", 2)
        return head(:unauthorized) unless scheme == "Bearer" && ActiveSupport::SecurityUtils.secure_compare(given.to_s, expected)

        render plain: Metrics.new.to_s, content_type: "text/plain; version=0.0.4"
      end
    end
  end
end
