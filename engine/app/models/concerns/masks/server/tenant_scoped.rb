module Masks
  module Server
    module TenantScoped
      extend ActiveSupport::Concern

      included do
        belongs_to :tenant, default: -> { Current.tenant }

        default_scope { where(tenant_id: Current.tenant&.id) }

        after_find :held_by_current_tenant!
      end

      private

        def held_by_current_tenant!
          return if !has_attribute?(:tenant_id) || Tenancy.holds?(tenant_id)

          raise Tenancy::Crossed, self.class.name
        end
    end
  end
end
