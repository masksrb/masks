module Masks
  module Server
    module ManageEndpoint
      extend ActiveSupport::Concern

      included do
        include RackOAuth2Endpoint
        include ResourceToken

        skip_forgery_protection
      end

      private

        def with_manage_token
          with_access_token(scope: ManageRoles::SCOPES) do |token|
            machine = machine_behind(token)

            next refuse_token("that token has no subject") if token.actor.nil? && machine.nil?

            standing = machine ? machine.held_manage_roles : ManageRoles.held(token.actor.scope_list)
            roles = ManageRoles.held(token.scope_list) & standing

            next refuse_token("that #{machine ? 'client' : 'actor'} no longer holds a manage role") if roles.empty?

            unless token.audience.include?(issuer.manage_resource)
              next refuse_token("that token was not issued for #{issuer.manage_resource}")
            end

            Current.set(acting_client: machine) { yield token, token.actor, roles }
          end
        end

        def machine_behind(token)
          token.client if token.actor_id.nil? && token.parent_id.nil?
        end
    end
  end
end
