module Masks
  module Server
    module Manage
      module Mutations
        class UpdateTenant < BaseMutation
          requires :owner

          argument :input, Types::TenantInput, description: "The settings to change."

          field :tenant, Types::TenantType, null: false

          PINS = {
            named_by: [ :names_pinned?, "MASKS_NAMED_BY pins what names an account here" ],
            dynamic_registration: [ :registration_pinned?, "MASKS_DYNAMIC_REGISTRATION pins dynamic registration here" ],
            pkce_required: [ :pkce_pinned?, "MASKS_PKCE_REQUIRED pins whether every client sends a code challenge here" ],
            browsers_only: [ :browsers_pinned?, "MASKS_BROWSERS_ONLY pins who may sign in here" ],
            blocked_agents: [ :agents_pinned?, "MASKS_BLOCKED_AGENTS pins the agents refused here" ]
          }.freeze
          ZERO_CLEARS = %i[key_rotation_days suspend_after delete_after event_retention_days].freeze

          def resolve(input:)
            tenant = Current.tenant
            settings = input.to_h.compact

            refuse_pinned!(tenant, settings.keys)
            check_choices!(settings)

            tenant.sign_in_policy = default_policy(settings.delete(:sign_in_policy)) if settings.key?(:sign_in_policy)
            tenant.assign_attributes(settings.to_h { |name, value| [ name, stored(name, value) ] })

            save!(tenant)

            audit!(Masks::Server::Event::TENANT_UPDATED, name: tenant.name)

            { tenant: tenant }
          end

          private

            def refuse_pinned!(tenant, names)
              PINS.slice(*names).each_value { |pinned, message| refuse!(message) if tenant.public_send(pinned) }
            end

            def check_choices!(settings)
              if settings.key?(:named_by) && !Masks::Server::Tenant::NAMES.include?(settings[:named_by])
                refuse!("an account is named by a nickname, an email or either")
              end

              if settings.key?(:dynamic_registration) && !Masks::Server::Tenant::REGISTRATIONS.include?(settings[:dynamic_registration])
                refuse!("dynamic registration is off, anything or bounded")
              end

              algorithm!(settings[:signing_algorithm], Masks::Server::SigningKey::TENANT_ALGORITHMS) if settings.key?(:signing_algorithm)
            end

            def stored(name, value)
              case name
              when *ZERO_CLEARS then value.nonzero?
              when *Masks::Server::Tenant::LINK_LIFETIMES.keys
                value.zero? ? Masks::Server::Tenant.default_link_lifetime(name) : value
              when :dynamic_client_scopes then offered_scopes(value)
              when :blocked_agents then value.presence
              when :risky_networks then networks(value)
              else value
              end
            end

            def offered_scopes(scopes)
              reserved = Scopes.reserved(scopes)
              refuse!("#{Scopes.join(reserved)} may not be offered to dynamic registration") if reserved.any?

              Scopes.join(scopes).presence
            end

            def networks(value)
              listed = value.split(/[\s,]+/).compact_blank
              unreadable = listed.size - Masks::Server::Risk.networks(listed.join(" ")).size
              refuse!("#{unreadable} of those address ranges could not be read") if unreadable.positive?

              listed.join("\n").presence
            end

            def default_policy(key)
              return nil if key.empty?

              policy = sign_in_policy!(key)
              refuse!("#{policy.name} is archived") if policy.archived?
              refuse!("#{policy.name} offers no password or passkey, so it cannot be the default managers sign in with") unless policy.local?

              policy
            end
        end
      end
    end
  end
end
