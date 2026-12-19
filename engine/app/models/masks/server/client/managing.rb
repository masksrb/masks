module Masks
  module Server
    class Client
      module Managing
        extend ActiveSupport::Concern

        included do
          validate :manage_roles_are_known
          validate :manage_roles_are_held_by_a_machine
        end

        def machine?
          protocol == OIDC && grants?(CLIENT_CREDENTIALS) && approved? && !public? && !dynamic? && !document? && !enrolled?
        end

        def held_manage_roles
          machine? && !archived? ? ManageRoles.held(manage_roles) : []
        end

        private

          def manage_roles_are_known
            unknown = Scopes.list(manage_roles) - ManageRoles::SCOPES

            errors.add(:manage_roles, "names #{unknown.join(', ')}, which is not a manage role") if unknown.any?
          end

          def manage_roles_are_held_by_a_machine
            return if Scopes.list(manage_roles).empty? || machine?

            errors.add(:manage_roles, "may only be held by an approved client that signs in as itself with client_credentials, " \
                                      "and never by a public client or one that registered itself")
          end
      end
    end
  end
end
