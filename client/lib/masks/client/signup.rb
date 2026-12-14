module Masks
  module Client
    class Signup
      ACTIVE = "active".freeze
      INVITED = "invited".freeze
      PENDING_CONFIRMATION = "pending_confirmation".freeze
      PENDING_APPROVAL = "pending_approval".freeze

      attr_reader :actor, :status, :session_transfer_token, :expires_in, :invitation_url

      def self.created(body)
        if !body["actor"].is_a?(Hash) || body["actor"]["sub"].to_s.empty?
          raise Refused.new(
            body["error"] || "invalid_signup_response",
            body["error_description"] || "the signup endpoint answered without an actor"
          )
        end

        new(body)
      end

      def initialize(body)
        @actor = body["actor"]
        @status = body["status"].to_s
        @session_transfer_token = body["session_transfer_token"]
        @expires_in = body["expires_in"]&.to_i
        @invitation_url = body["invitation_url"]
      end

      def subject
        actor["sub"]
      end

      def active?
        status == ACTIVE
      end

      def invited?
        status == INVITED
      end

      def pending?
        [ PENDING_CONFIRMATION, PENDING_APPROVAL ].include?(status)
      end

      def to_h
        {
          "actor" => actor,
          "status" => status,
          "session_transfer_token" => session_transfer_token,
          "expires_in" => expires_in,
          "invitation_url" => invitation_url
        }.compact
      end
    end
  end
end
