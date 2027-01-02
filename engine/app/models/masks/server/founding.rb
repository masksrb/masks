module Masks
  module Server
    class Founding
      class Refused < StandardError
        attr_reader :refusals

        def initialize(refusals)
          @refusals = refusals

          super(refusals.map { |held| held["reason"] }.join(", "))
        end
      end

      attr_reader :client, :key, :name, :organization, :owner

      def initialize(client:, key:, name:, owner:)
        @client = client
        @key = key.to_s.strip.downcase
        @name = name.to_s.strip.presence || @key
        @subject = owner.to_s.strip
      end

      def create!
        @owner = Subjects.locate(@subject)

        refuse!("missing-owner", "owner") if @subject.empty?
        refuse!("unknown-owner", "owner") if owner.nil? || owner.suspended?
        refuse!("missing-key", "key") if key.empty?

        Organization.transaction do
          refuse!("taken-key", "key") if Organization.exists?(key: key)

          @organization = Organization.new(key: key, name: name)
          refuse!("invalid-key", "key") unless organization.save

          Event.record!(Event::ORGANIZATION_CREATED, actor: owner, by: owner, client: client, organization: organization.key)
          Members.enroll!(organization, owner, role: Organization::OWNER, by: owner)
        end

        self
      rescue ActiveRecord::RecordNotUnique
        refuse!("taken-key", "key")
      rescue Members::Refused => refusal
        raise Refused.new([ { "field" => "owner", "reason" => "refused-owner", "description" => refusal.message } ])
      end

      def as_json(*)
        {
          "organization" => { "id" => organization.uuid, "key" => organization.key, "name" => organization.name },
          "owner" => @subject
        }
      end

      private

        def refuse!(reason, field)
          raise Refused.new([ { "field" => field, "reason" => reason } ])
        end
    end
  end
end
