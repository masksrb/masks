module Masks
  module Server
    class CheckDomainClaimsJob < ApplicationJob
      queue_as :maintenance
      across_tenants!

      def perform
        each_tenant { check }
      end

      private

        def check
          DomainClaim.find_each do |claim|
            was = claim.verified?

            claim.check!

            Event.record!(Event::DOMAIN_VERIFIED, by: nil, domain: claim.domain) if claim.verified? && !was
            Event.record!(Event::DOMAIN_RELEASED, by: nil, domain: claim.domain, reason: "record gone") if was && !claim.verified?
          rescue DomainClaim::Taken => e
            ::Rails.error.report(e, handled: true, severity: :warning, source: "masks", context: { tenant: Current.tenant.subdomain, domain: claim.domain })
            ::Rails.logger.warn(e.message)
          end

          Current.tenant.unserve_uncovered!("record gone")
        end
    end
  end
end
