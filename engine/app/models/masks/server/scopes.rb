module Masks
  module Server
    module Scopes
      OPENID = "openid".freeze
      PROFILE = "profile".freeze
      EMAIL = "email".freeze
      OFFLINE = "offline_access".freeze
      IDENTITIES = "identities".freeze
      ORGANIZATION = "organization".freeze
      GROUPS = "groups".freeze
      MEMBERSHIPS = "memberships".freeze
      MANAGE = "masks:manage".freeze
      MANAGE_SECURITY = "masks:manage:security".freeze
      MANAGE_SUPPORT = "masks:manage:support".freeze
      MANAGE_READ = "masks:manage:read".freeze
      HANDSHAKE = "masks:handshake".freeze
      SCIM = "masks:scim".freeze
      SIGNALS = "masks:signals".freeze
      SIGNUP = "masks:signup".freeze
      ORGANIZATIONS = "masks:organizations".freeze
      APPROVE = "masks:approve".freeze
      DELEGATE = "masks:delegate:".freeze

      DESCRIBED = {
        OPENID => "openid",
        PROFILE => "profile",
        EMAIL => "email",
        OFFLINE => "offline_access",
        IDENTITIES => "identities",
        ORGANIZATION => "organization",
        GROUPS => "groups",
        MEMBERSHIPS => "memberships",
        MANAGE => "manage",
        MANAGE_SECURITY => "manage_security",
        MANAGE_SUPPORT => "manage_support",
        MANAGE_READ => "manage_read",
        HANDSHAKE => "handshake",
        SCIM => "scim",
        SIGNALS => "signals",
        SIGNUP => "signup",
        ORGANIZATIONS => "organizations",
        APPROVE => "approve"
      }.freeze

      STANDARD = [ OPENID, PROFILE, EMAIL, OFFLINE, IDENTITIES, ORGANIZATION, GROUPS ].freeze
      EVERYONE = [ GROUPS, MEMBERSHIPS, APPROVE ].freeze
      PERSONAL = (STANDARD + [ MEMBERSHIPS, MANAGE, MANAGE_SECURITY, MANAGE_SUPPORT, MANAGE_READ, HANDSHAKE, APPROVE ]).freeze
      NAMESPACE = "masks:".freeze

      class << self
        def list(value)
          case value
          when nil then []
          when Array then value
          else value.to_s.split(/[\s,]+/)
          end.map(&:to_s).reject(&:empty?).uniq.sort
        end

        def join(value)
          list(value).join(" ")
        end

        def prefix?(scope)
          scope.to_s.end_with?(":")
        end

        def covered?(available, scope)
          return false if prefix?(scope)
          return true if list(available).include?(scope)

          list(available).any? do |entry|
            prefix?(entry) && scope.start_with?(entry) && scope.length > entry.length
          end
        end

        def refused(available, requested)
          list(requested).reject { |scope| covered?(available, scope) }
        end

        def granted(requested, available)
          list(requested).select { |scope| covered?(available, scope) }
        end

        def union(*values)
          list(values.flat_map { |value| list(value) })
        end

        def covers?(available, requested)
          refused(available, requested).empty?
        end

        def delegations(value)
          list(value).select { |scope| delegated_provider(scope) }
        end

        def delegable(value)
          list(value).select { |scope| scope.start_with?(DELEGATE) }
        end

        def delegated_provider(scope)
          scope.to_s.delete_prefix(DELEGATE).presence if scope.to_s.start_with?(DELEGATE)
        end

        def concrete(value)
          list(value).reject { |scope| prefix?(scope) }
        end

        def unattended(value)
          list(value).reject { |scope| PERSONAL.include?(scope) || scope.start_with?(DELEGATE) }
        end

        def reserved(value)
          list(value).select { |scope| scope.start_with?(NAMESPACE) && scope != APPROVE }
        end

        def description_for(scope, locale: I18n.locale)
          return I18n.t("scopes.delegates", locale: locale) if scope == DELEGATE

          if prefix?(scope)
            return I18n.t("scopes.namespace", namespace: scope.chomp(":"), locale: locale)
          end

          if (provider = delegated_provider(scope))
            named = Provider.find_by(key: provider)&.name || provider
            return I18n.t("scopes.delegate", provider: named, locale: locale)
          end

          key = DESCRIBED[scope]
          return I18n.t("scopes.#{key}", locale: locale) if key

          I18n.t("scopes.generic", name: scope, locale: locale)
        end
      end
    end
  end
end
