module Masks
  module Job
    extend ActiveSupport::Concern

    KEY = Server::Tenancy::Job::KEY

    def initialize(...)
      super

      @masks_tenant = Server::Current.tenant&.uuid
    end

    def serialize
      held = super

      held.key?(KEY) || @masks_tenant.nil? ? held : held.merge(KEY => @masks_tenant)
    end

    def deserialize(job_data)
      super

      @masks_tenant = job_data[KEY]
    end

    def perform_now
      tenant = masks_tenant

      tenant ? Server::Tenancy.switch(tenant) { super } : super
    end

    def masks_tenant
      return nil if @masks_tenant.blank? || @masks_tenant == Server::Tenancy::Job::EVERY

      Server::Tenant.active.find_by(uuid: @masks_tenant)
    end
  end
end
