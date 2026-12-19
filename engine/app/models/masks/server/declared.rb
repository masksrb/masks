module Masks
  module Server
    class Declared
      class Invalid < StandardError; end

      def self.apply!(path = ::Rails.configuration.masks.config_path)
        return [] if path.blank?

        new(YAML.safe_load_file(path, aliases: false) || {}).apply!
      rescue Errno::ENOENT
        raise Invalid, "MASKS_CONFIG names #{path}, which does not exist"
      rescue Psych::Exception => e
        raise Invalid, "#{path} is not YAML masks can read: #{e.message}"
      end

      def initialize(document)
        raise Invalid, "the declared configuration must be a mapping" unless document.is_a?(Hash)

        @document = document.except("limits")
      end

      def apply!
        tenants.flat_map do |tenant, declared|
          source = Source.configured
          Tenancy.switch(tenant) { Applier.new(tenant, declared, source).apply! }

          source.lines.map(&:text)
        end
      end

      private

        def tenants
          return [] if @document.empty?

          if @document.key?("tenants")
            named = @document.fetch("tenants") || {}
            raise Invalid, "tenants must map each subdomain to its settings" unless named.is_a?(Hash)

            named.map do |subdomain, declared|
              [ Tenant.active.find_by(subdomain: subdomain) || raise(Invalid, "no tenant called #{subdomain}"), declared || {} ]
            end
          else
            pinned = ::Rails.configuration.masks.tenant
            served = pinned ? Tenant.active.where(subdomain: pinned).to_a : Tenant.active.to_a
            raise Invalid, "name each tenant under tenants: when this server serves more than one" unless served.one?

            [ [ served.first, @document ] ]
          end
        end
    end
  end
end
