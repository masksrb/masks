module Masks
  module Client
    class Founded
      attr_reader :organization, :owner

      def self.created(body)
        if !body["organization"].is_a?(Hash) || body["organization"]["key"].to_s.empty?
          raise Refused.new(
            body["error"] || "invalid_organization_response",
            body["error_description"] || "the organization endpoint answered without an organization"
          )
        end

        new(body)
      end

      def initialize(body)
        @organization = body["organization"]
        @owner = body["owner"]
      end

      def key
        organization["key"]
      end

      def name
        organization["name"]
      end

      def to_h
        { "organization" => organization, "owner" => owner }.compact
      end
    end
  end
end
