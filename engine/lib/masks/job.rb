module Masks
  module Job
    extend ActiveSupport::Concern

    KEY = "masks_tenant".freeze

    def initialize(...)
      super

      @masks_tenant = Server::Current.tenant&.uuid
    end

    def serialize
      held = super

      return held if engine_job? || @masks_tenant.nil?

      held.merge(KEY => @masks_tenant)
    end

    def deserialize(job_data)
      super

      @masks_tenant = job_data[KEY]
    end

    def perform_now
      tenant = masks_tenant unless engine_job?

      tenant ? Server::Tenancy.switch(tenant) { super } : super
    end

    def masks_tenant
      return nil if @masks_tenant.blank?

      Server::Tenant.active.find_by(uuid: @masks_tenant)
    end

    private

      def engine_job?
        is_a?(Server::Tenancy::Job)
      end
  end
end
