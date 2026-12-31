module Masks
  module Server
    class MachineGrantPolicy < Policy
      checks :client_may_sign_in_as_itself,
             :authorization_details_are_left_out,
             :scopes_are_available,
             :a_scope_is_held,
             :audience_is_available,
             :organizations_still_stand

      delegate :client, :requested_scopes, :requested_audience, :authorization_details,
               :available_scopes, :granted_scopes, :available_audience, :granted_audience, to: :subject

      private

        def client_may_sign_in_as_itself
          return if client.grants?(Client::CLIENT_CREDENTIALS) && client.approved? && !client.public?

          deny!("unauthorized_client", "this client is not registered for client_credentials")
        end

        def authorization_details_are_left_out
          return if authorization_details.blank?

          deny!("invalid_authorization_details", "authorization_details is not offered for client_credentials")
        end

        def scopes_are_available
          refused = Scopes.refused(available_scopes, requested_scopes)
          return if refused.empty?

          if subject.managing? && Scopes.covers?(client.unattended_scopes, refused)
            deny!("invalid_scope", "a token for the manage API carries manage roles alone, so ask for #{refused.join(', ')} separately")
          end

          deny!("invalid_scope", "this client may not ask for #{refused.join(', ')} on its own behalf")
        end

        def a_scope_is_held
          deny!("invalid_scope", "this client has no scope it may hold on its own behalf") if granted_scopes.empty?
        end

        def audience_is_available
          refused = requested_audience - available_audience

          deny!("invalid_target", "resource was not authorized: #{refused.join(', ')}") if refused.any?
        end

        def organizations_still_stand
          patterns = Array(client.enrolled_by&.resources).select { |value| Addressing.usable?(value) }
          gone = granted_audience.select do |value|
            patterns.any? { |pattern| Addressing.key(pattern, value) } && Addressing.organization(patterns, value).nil?
          end

          deny!("invalid_target", "the organization at #{gone.join(', ')} is gone") if gone.any?
        end
    end
  end
end
