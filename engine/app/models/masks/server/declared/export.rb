module Masks
  module Server
    class Declared
      class Export
        PREFIX = "TENANT".freeze
        LISTED = %w[scopes signup_scopes delegated_scopes required_scopes dynamic_client_scopes].freeze
        HIDDEN = %w[private_key client_secret].freeze

        def initialize(tenant, secrets: false)
          @tenant = tenant
          @secrets = secrets
          @variables = Set.new
        end

        def secrets?
          @secrets
        end

        def filename
          "#{@tenant.subdomain}-#{Date.current.iso8601}#{'-with-secrets' if secrets?}.yml"
        end

        def to_yaml
          document.to_yaml(line_width: -1)
        end

        def document
          @document ||= Tenancy.switch(@tenant) do
            settings.merge(
              "logo" => logo, "custom_host" => @tenant.custom_host, "captcha" => captcha,
              "sign_in_policy" => policy_key(@tenant.sign_in_policy),
              "policies" => policies, "mail_templates" => mail_templates, "senders" => senders,
              "organizations" => organizations, "providers" => providers, "domains" => domains, "fields" => fields,
              "groups" => groups, "apps" => apps, "ldap_credentials" => ldap_credentials, "event_streams" => event_streams
            ).reject { |key, value| Keys::TENANT_SETTINGS.exclude?(key) && value.blank? }
          end
        end

        private

          def settings
            blank = Tenant.new
            held = Keys::TENANT_SETTINGS.index_with { |name| stored(@tenant, name) }.reject { |name, value| value == stored(blank, name) }
            held["risky_networks"] = held["risky_networks"].split("\n") if held["risky_networks"]

            listed({ "name" => @tenant.name }.merge(held))
          end

          def stored(tenant, name)
            return tenant[name] unless name.start_with?("ldap_")

            ActiveModel::Type::Boolean.new.cast(tenant.public_send(name)) || nil
          end

          def settings_of(record, names, blank = record.class.new)
            listed(names.index_with { |name| record[name] }.reject { |name, value| value == blank[name] })
          end

          def listed(held)
            held.to_h { |name, value| [ name, LISTED.include?(name) ? Scopes.list(value) : value ] }
          end

          def logo
            held = TenantLogo.find_by(tenant_id: @tenant.id)

            "data:#{held.content_type};base64,#{Base64.strict_encode64(held.data)}" if held
          end

          def captcha
            return nil if @tenant.captcha_service.blank?

            { "service" => @tenant.captcha_service, "site_key" => @tenant.captcha_site_key }
              .merge(secret("secret", @tenant.captcha_secret, "captcha"))
          end

          def policy_key(policy)
            policy.key if policy && !policy.archived?
          end

          def policies
            SignInPolicy.active.order(:key).to_h do |policy|
              [ policy.key, { "name" => policy.name }.merge(settings_of(policy, Keys::POLICY_SETTINGS)) ]
            end
          end

          def mail_templates
            MailTemplate.order(:kind).to_h { |template| [ template.kind, template.slice("subject", "message").to_h.compact ] }
          end

          def senders
            Sender.active.order(:key).to_h do |sender|
              config = sender.class.fields.reject(&:secret).filter_map { |field| [ field.key, sender[field.key] ] if sender[field.key] != field.default }.to_h
              sender.secrets_held.each { |name| config.merge!(secret(name, sender[name], "sender", sender.key)) }

              [ sender.key, { "service" => sender.service, "name" => sender.name, "primary" => sender.primary, "config" => config }.reject { |_, value| value == {} } ]
            end
          end

          def organizations
            Organization.active.order(:key).to_h do |organization|
              [ organization.key, {
                "name" => organization.name, "roles" => organization.roles.presence, "sign_in_policy" => policy_key(organization.sign_in_policy)
              }.compact ]
            end
          end

          def providers
            kept_providers.to_h do |provider|
              held = { "name" => provider.name, "preset" => provider.preset, "protocol" => provider.protocol, "organization" => provider.organization&.key }.compact
              held.merge!(settings_of(provider, Keys::PROVIDER_SETTINGS))
              HIDDEN.each { |name| held.merge!(secret(name, provider[name], "provider", provider.key)) if provider[name].present? }

              [ provider.key, held ]
            end
          end

          def kept_providers
            @kept_providers ||= Provider.active.includes(:organization).order(:key).reject { |provider| provider.organization&.archived? }
          end

          def provider_key(provider)
            provider.key if provider && kept_providers.include?(provider)
          end

          def domains
            DomainClaim.includes(:provider).order(:domain).to_h { |claim| [ claim.domain, { "provider" => provider_key(claim.provider) }.compact ] }
          end

          def fields
            ProfileField.order(:key).to_h do |field|
              [ field.key, { "name" => field.name }.merge(settings_of(field, %w[description multiple self_service])) ]
            end
          end

          def groups
            Group.includes(:provider).order(:key).to_h do |group|
              held = { "name" => group.name, "gid_number" => group.gid_number }.compact
              filled = group.sourced? && (group.source != Group::PROVIDER || provider_key(group.provider))
              held.merge!(settings_of(group, %w[source rule upstream_group parent_labels])) if filled
              held["provider"] = group.provider.key if filled && group.source == Group::PROVIDER

              [ group.key, held ]
            end
          end

          def apps
            kept_apps.order(:client_id).includes(:sign_in_policy).to_h { |client| [ client.client_id, app(client) ] }
          end

          def kept_apps
            Client.active.approved.where(dynamic: false, enrolled_by_id: nil, metadata_expires_at: nil).where.not(client_id: Client::CONSOLE_ID)
          end

          def app(client)
            oidc = client.protocol == Client::OIDC
            blank = Client.new(grant_types: oidc ? Apps::SIGNED_IN_BY_CODE : [], consent_required: false,
                               token_endpoint_auth_method: oidc ? Client::DEFAULT_AUTH_METHOD : "none")

            held = {
              "name" => client.name, "url" => client.client_uri, "protocol" => (client.protocol unless oidc),
              "redirect_uris" => client.redirect_uris.presence, "scopes" => Scopes.list(client.allowed_scopes),
              "allowed_groups" => client.allowed_groups.presence, "sign_in_policy" => policy_key(client.sign_in_policy),
              "access_token_lifetime" => client.access_token_lifetime, "refresh_token_lifetime" => client.refresh_token_lifetime,
              "refresh_token_absolute_lifetime" => client.refresh_token_absolute_lifetime,
              "manage_roles" => Scopes.list(client.manage_roles).presence
            }.compact.merge(settings_of(client, Keys::APP_SETTINGS, blank))

            return held unless client.secret? && client.secret_digest.present?
            return held.merge("client_secret_digest" => client.secret_digest) if secrets?

            held.merge(secret("client_secret", nil, "app", client.client_id))
          end

          def ldap_credentials
            LdapCredential.live.includes(:client).sort_by(&:label).reject { |held| held.client&.archived? }.to_h do |held|
              password = secrets? ? { "secret_digest" => held.digest } : secret("secret", nil, "ldap", held.label)

              [ held.label, { "app" => held.client&.client_id }.compact.merge(password) ]
            end
          end

          def event_streams
            EventStream.active.includes(:organization).order(:key).reject { |stream| stream.organization&.archived? }.to_h do |stream|
              [ stream.key, {
                "name" => stream.name, "url" => stream.url, "actions" => stream.actions.presence, "organization" => stream.organization&.key
              }.compact.merge(secret("secret", stream.secret, "stream", stream.key)) ]
            end
          end

          def secret(name, value, *owner)
            return { name => value } if secrets?

            { "#{name}_env" => variable(*owner, name) }
          end

          def variable(*parts)
            base = [ PREFIX, *parts ].join("_").upcase.gsub(/[^A-Z0-9]+/, "_")
            name = base
            count = 1
            name = "#{base}_#{count += 1}" until @variables.add?(name)

            name
          end
      end
    end
  end
end
