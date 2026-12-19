module Masks
  module Server
    class RefreshSamlMetadataJob < ApplicationJob
      queue_as :maintenance
      across_tenants!

      def perform
        each_tenant { refresh }
      end

      private

        def refresh
          Provider.active.where(protocol: Provider.protocols_like(Provider::SAML)).where.not(metadata_url: [ nil, "" ]).find_each do |provider|
            provider.federation.refresh_metadata!
          rescue Provider::Untrusted, Provider::Refused, Provider::Unreachable, ActiveRecord::RecordInvalid => e
            ::Rails.error.report(e, handled: true, severity: :warning, source: "masks", context: { tenant: Current.tenant.subdomain, provider: provider.key })
            ::Rails.logger.warn("saml metadata for #{provider.key} was not refreshed: #{e.message}")
          end
        end
    end
  end
end
