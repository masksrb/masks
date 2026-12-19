module Masks
  module Server
    class Import
      class Invalid < StandardError; end

      def self.apply!(tenant: nil, &block)
        tenant = resolve(tenant)

        Tenancy.switch(tenant) do
          import = new(tenant)
          import.instance_exec(import, &block)
          import
        end
      end

      def self.resolve(given)
        return given if given.is_a?(Tenant)

        if given.present?
          return Tenant.active.find_by(subdomain: given.to_s) || raise(Invalid, "no tenant called #{given}")
        end

        Tenant.declare! if Tenant.declared.any?
        served = Tenant.pinned ? Tenant.active.where(subdomain: Tenant.pinned).to_a : Tenant.active.to_a

        served.one? ? served.first : raise(Invalid, "name the tenant with tenant: when this server serves more than one")
      end

      attr_reader :tenant, :created, :kept

      def initialize(tenant)
        @tenant = tenant
        @created = []
        @kept = []
      end

      def actor(email:, password_digest: nil, nickname: nil, **attributes)
        address = email.to_s.strip.downcase
        raise Invalid, "an imported account needs an email address" if address.blank?

        digest = ImportedHash.digest(password_digest)

        found = Actor.find_by(email: address)

        if found
          @kept << found
          return found
        end

        imported = Actor.new(email: address, **attributes)
        imported.nickname = nickname.presence || free_nickname(address, imported)
        imported.password_digest = digest
        imported.activated_at ||= Time.current
        imported.save!
        ImportedHash.forget_recipes!(tenant) if ImportedHash.holds?(digest)

        @created << imported
        imported
      rescue ImportedHash::Malformed => e
        raise Invalid, "#{address}: #{e.message}"
      rescue ActiveRecord::RecordInvalid => e
        raise Invalid, "#{address}: #{e.record.errors.full_messages.to_sentence}"
      rescue ActiveModel::UnknownAttributeError => e
        raise Invalid, "#{address}: #{e.attribute} is not a column of an actor"
      end

      def summary
        "imported #{created.size} #{'account'.pluralize(created.size)} into #{tenant.subdomain}, " \
          "and #{kept.size} #{'was'.pluralize(kept.size)} already there"
      end

      private

        def free_nickname(address, imported)
          base = address.split("@").first.to_s.gsub(/[^a-z0-9._-]/, "").sub(/\A[._-]+/, "").presence || "person"

          candidates = Enumerator.new do |yielder|
            yielder << base
            (2..).each { |n| yielder << "#{base}#{n}" }
          end

          candidates.find { |candidate| nickname_free?(candidate, imported) }
        end

        def nickname_free?(candidate, imported)
          !Actor.where("lower(nickname) = ?", candidate.downcase).exists? &&
            !ReleasedNickname.held_from?(candidate, imported)
        end
    end
  end
end
