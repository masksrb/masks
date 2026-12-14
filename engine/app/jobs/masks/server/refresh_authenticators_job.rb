module Masks
  module Server
    class RefreshAuthenticatorsJob < ApplicationJob
      queue_as :maintenance
      across_tenants!

      def perform(store: FidoMetadata::Store.new)
        Authenticators.refresh!(store: store)
      rescue Authenticators::Unreachable => e
        ::Rails.error.report(e, handled: true, severity: :warning, source: "masks")
        ::Rails.logger.warn("authenticator metadata was not refreshed: #{e.message}")
      end
    end
  end
end
