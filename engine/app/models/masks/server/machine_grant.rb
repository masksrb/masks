module Masks
  module Server
    class MachineGrant
      attr_reader :client, :issuer, :requested_scopes, :requested_audience, :authorization_details

      def initialize(client:, issuer:, scope: nil, resource: nil, authorization_details: nil)
        @client = client
        @issuer = issuer
        @requested_scopes = Scopes.list(scope)
        @requested_audience = Array(resource)
        @authorization_details = authorization_details
      end

      def managing?
        return true if requested_audience.include?(issuer.manage_resource) || ManageRoles.any?(requested_scopes)

        requested_scopes.empty? && requested_audience.empty? && client.unattended_scopes.empty?
      end

      def available_scopes
        managing? ? client.held_manage_roles : client.unattended_scopes
      end

      def granted_scopes
        requested_scopes.presence || Scopes.concrete(available_scopes)
      end

      def available_audience
        return [ issuer.manage_resource ] if managing? && client.held_manage_roles.any?

        client.resources.presence || [ client.client_id ]
      end

      def granted_audience
        requested_audience.presence || available_audience
      end

      def perform!(jkt: nil)
        MachineGrantPolicy.new(self).call

        AccessToken.issue!(
          issuer: issuer, actor: nil, client: client,
          scopes: granted_scopes, audience: granted_audience, jkt: jkt
        )
      end
    end
  end
end
