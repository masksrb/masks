module Masks
  module Server
    module Manage
      module Mutations
        class UpdateTenant < BaseMutation
          requires :owner

          argument :name, String, required: false
          argument :dynamic_client_scopes, [ String ], required: false
          argument :dynamic_registration, String, required: false
          argument :signing_algorithm, String, required: false, description: "RS256, ES384, or ES256 for the tokens the tenant signs. New RS256 keys are 4096-bit RSA, and ES384 keys use P-384. SAML always signs with RSA."
          argument :pkce_required, Boolean, required: false,
                                            description: "Whether every client has to send a PKCE code challenge. Off asks it only of public clients."
          argument :named_by, String, required: false
          argument :browsers_only, Boolean, required: false
          argument :blocked_agents, String, required: false
          argument :sign_in_policy, ID, required: false
          argument :suspend_after, Integer, required: false
          argument :delete_after, Integer, required: false
          argument :risky_networks, String, required: false,
                                            description: "Address ranges, one per line in CIDR form, that add to a sign-in's risk score."
          argument :event_retention_days, Integer, required: false,
                                                   description: "Days to keep events, from 30 to 2555. Zero keeps the default of 180."

          argument :ldap_enabled, Boolean, required: false,
                                         description: "Whether the LDAP directory answers for this tenant."
          argument :ldap_password_only, Boolean, required: false,
                                                 description: "Lets a password alone bind to LDAP for accounts that would otherwise need a second factor."

          argument :accent_color, String, required: false,
                   description: "A color such as #3355aa for buttons and headings on sign-in and account pages. Empty goes back to masks' own."

          argument :key_rotation_days, Integer, required: false,
                   description: "Days between scheduled signing key rotations, from 7 to 365. Zero leaves rotation to a manager."

          argument :invitation_lifetime, Integer, required: false,
                   description: "Seconds an invitation to an account stays valid, from an hour to 30 days. Zero goes back to 7 days."
          argument :organization_invitation_lifetime, Integer, required: false,
                   description: "Seconds an invitation to an organization stays open after it was last sent, from an hour to 30 days. Zero goes back to 14 days."
          argument :password_reset_lifetime, Integer, required: false,
                   description: "Seconds a password reset link stays valid, from 5 minutes to a day. Zero goes back to 30 minutes."
          argument :email_verification_lifetime, Integer, required: false,
                   description: "Seconds an email confirmation link stays valid, from an hour to 14 days. Zero goes back to 2 days."

          field :tenant, Types::TenantType, null: false

          def resolve(name: nil, dynamic_client_scopes: nil, dynamic_registration: nil, pkce_required: nil, signing_algorithm: nil,
                      named_by: nil, browsers_only: nil, blocked_agents: nil, sign_in_policy: nil,
                      suspend_after: nil, delete_after: nil, event_retention_days: nil, risky_networks: nil,
                      accent_color: nil, key_rotation_days: nil, ldap_enabled: nil, ldap_password_only: nil, **link_lifetimes)
            tenant = Current.tenant

            link_lifetimes.compact.each do |name, seconds|
              tenant[name] = seconds.zero? ? Masks::Server::Tenant.default_link_lifetime(name) : seconds
            end

            tenant.name = name unless name.nil?
            tenant.accent_color = accent_color unless accent_color.nil?
            tenant.key_rotation_days = key_rotation_days.zero? ? nil : key_rotation_days unless key_rotation_days.nil?
            tenant.ldap_enabled = ldap_enabled unless ldap_enabled.nil?
            tenant.ldap_password_only = ldap_password_only unless ldap_password_only.nil?

            unless named_by.nil?
              refuse!("MASKS_NAMED_BY pins what names an account here") if tenant.names_pinned?

              refuse!("an account is named by a nickname, an email or either") unless
                Masks::Server::Tenant::NAMES.include?(named_by)

              tenant.named_by = named_by
            end

            unless dynamic_registration.nil?
              if tenant.registration_pinned?
                refuse!("MASKS_DYNAMIC_REGISTRATION pins dynamic registration here")
              end

              unless Masks::Server::Tenant::REGISTRATIONS.include?(dynamic_registration)
                refuse!("dynamic registration is off, anything or bounded")
              end

              tenant.dynamic_registration = dynamic_registration
            end

            tenant.signing_algorithm = algorithm!(signing_algorithm, Masks::Server::SigningKey::TENANT_ALGORITHMS) unless signing_algorithm.nil?

            unless pkce_required.nil?
              refuse!("MASKS_PKCE_REQUIRED pins whether every client sends a code challenge here") if tenant.pkce_pinned?

              tenant.pkce_required = pkce_required
            end

            unless dynamic_client_scopes.nil?
              reserved = Scopes.reserved(dynamic_client_scopes)

              if reserved.any?
                refuse!("#{Scopes.join(reserved)} may not be offered to dynamic registration")
              end

              tenant.dynamic_client_scopes = Scopes.join(dynamic_client_scopes).presence
            end

            unless browsers_only.nil?
              refuse!("MASKS_BROWSERS_ONLY pins who may sign in here") if tenant.browsers_pinned?

              tenant.browsers_only = browsers_only
            end

            unless blocked_agents.nil?
              refuse!("MASKS_BLOCKED_AGENTS pins the agents refused here") if tenant.agents_pinned?

              tenant.blocked_agents = blocked_agents.presence
            end

            unless sign_in_policy.nil?
              tenant.sign_in_policy = sign_in_policy.empty? ? nil : sign_in_policy!(sign_in_policy)

              refuse!("#{tenant.sign_in_policy.name} is archived") if tenant.sign_in_policy&.archived?

              if tenant.sign_in_policy && !tenant.sign_in_policy.local?
                refuse!("#{tenant.sign_in_policy.name} offers no password or passkey, so it cannot be the default managers sign in with")
              end
            end

            tenant.suspend_after = suspend_after.nonzero? unless suspend_after.nil?
            tenant.delete_after = delete_after.nonzero? unless delete_after.nil?
            tenant.event_retention_days = event_retention_days.nonzero? unless event_retention_days.nil?

            unless risky_networks.nil?
              listed = risky_networks.split(/[\s,]+/).compact_blank
              unreadable = listed.size - Masks::Server::Risk.networks(listed.join(" ")).size
              refuse!("#{unreadable} of those address ranges could not be read") if unreadable.positive?

              tenant.risky_networks = listed.join("\n").presence
            end

            save!(tenant)

            audit!(Masks::Server::Event::TENANT_UPDATED, name: tenant.name)

            { tenant: tenant }
          end
        end
      end
    end
  end
end
