module Masks
  module Server
    class Declared
      class Invalid < StandardError; end

      TENANT_SETTINGS = (%w[name accent_color named_by dynamic_registration dynamic_client_scopes signing_algorithm
                            pkce_required browsers_only blocked_agents suspend_after delete_after event_retention_days
                            risky_networks key_rotation_days ldap_enabled ldap_password_only
                            ldap_posix] +
                         Tenant::LINK_LIFETIMES.keys.map(&:to_s)).freeze
      TENANT_KEYS = (TENANT_SETTINGS + %w[logo captcha policy policies mail_templates senders providers fields managers actors groups apps]).freeze
      PINS = {
        "named_by" => [ :names_pinned?, "MASKS_NAMED_BY" ],
        "dynamic_registration" => [ :registration_pinned?, "MASKS_DYNAMIC_REGISTRATION" ],
        "pkce_required" => [ :pkce_pinned?, "MASKS_PKCE_REQUIRED" ],
        "browsers_only" => [ :browsers_pinned?, "MASKS_BROWSERS_ONLY" ],
        "blocked_agents" => [ :agents_pinned?, "MASKS_BLOCKED_AGENTS" ]
      }.freeze
      CAPTCHA_KEYS = %w[service site_key secret secret_env].freeze
      MAIL_TEMPLATE_KEYS = %w[subject message].freeze
      SENDER_KEYS = %w[service name config primary].freeze
      PROVIDER_KEYS = %w[name preset preset_values protocol authorization_url token_url client_id client_secret
                         client_secret_env userinfo_url emails_url scopes authorize_params claims subject_claim issuer
                         jwks_uri token_auth_method response_mode team_id key_id private_key private_key_env
                         idp_entity_id idp_sso_url idp_certificates metadata_url name_id_format role trusts_email
                         receives_signals email_domains signup_scopes delegates delegated_scopes delegation_params
                         resource_url].freeze
      CREDENTIAL_KEYS = %w[password password_env otp_secret otp_secret_env].freeze
      FIELD_KEYS = %w[name description multiple self_service].freeze
      POSIX_KEYS = %w[uid_number gid_number home_directory login_shell].freeze
      DESCRIBED_KEYS = (%w[fields ssh_keys] + POSIX_KEYS).freeze
      MANAGER_KEYS = (%w[nickname] + CREDENTIAL_KEYS + DESCRIBED_KEYS).freeze
      ACTOR_KEYS = (%w[email scopes] + CREDENTIAL_KEYS + DESCRIBED_KEYS).freeze
      POLICY_KEYS = %w[name signup nickname email email_verified phone phone_verified password_minimum password_required
                       refuse_common_passwords refuse_breached_passwords first_factors second_factors
                       second_factor_required apps_require_second_factor proof_of_work captcha risk_step_up_at
                       risk_refuse_at session_lifetime session_idle_timeout email_domains providers confirmation
                       hidden signup_scopes passkey_attestation passkey_models refuse_compromised_passkeys].freeze
      CLIENT_SETTINGS = %w[grant_types post_logout_redirect_uris resources required_scopes subject_type
                           dpop_bound_access_tokens sector_identifier_uri backchannel_logout_uri
                           backchannel_logout_session_required require_pushed_authorization_requests jwks jwks_uri
                           require_signed_request_object token_endpoint_auth_method id_token_signed_response_alg
                           access_token_signed_response_alg
                           saml_entity_id saml_certificate saml_name_id_format saml_requests_signed saml_idp_initiated
                           saml_attributes released_fields saml_slo_url consent_required app_passwords forward_auth_rules logo_uri tos_uri
                           policy_uri consent_lifetime authorization_details_types authorization_details_schemas].freeze
      APP_KEYS = (%w[preset url slug name client_id client_secret_env redirect_uris scopes allowed_groups sign_in_policy
                     access_token_lifetime refresh_token_lifetime refresh_token_absolute_lifetime manage_roles] + CLIENT_SETTINGS).freeze

      def self.apply!(path = ::Rails.configuration.masks.config_path)
        return [] if path.blank?

        new(YAML.safe_load_file(path, aliases: false) || {}).apply!
      rescue Errno::ENOENT
        raise Invalid, "MASKS_CONFIG names #{path}, which does not exist"
      rescue Psych::Exception => e
        raise Invalid, "#{path} is not YAML masks can read: #{e.message}"
      end

      def initialize(document)
        raise Invalid, "the declared configuration must be a mapping" unless document.is_a?(Hash)

        @document = document.except("limits")
      end

      def apply!
        tenants.flat_map do |tenant, declared|
          Tenancy.switch(tenant) { apply_tenant(tenant, declared) }
        end
      end

      private

        def tenants
          return [] if @document.empty?

          if @document.key?("tenants")
            @document.fetch("tenants").map do |subdomain, declared|
              [ Tenant.active.find_by(subdomain: subdomain) || raise(Invalid, "no tenant called #{subdomain}"), declared || {} ]
            end
          else
            pinned = ::Rails.configuration.masks.tenant
            served = pinned ? Tenant.active.where(subdomain: pinned).to_a : Tenant.active.to_a
            raise Invalid, "name each tenant under tenants: when this server serves more than one" unless served.one?

            [ [ served.first, @document ] ]
          end
        end

        def apply_tenant(tenant, declared)
          known!(declared, TENANT_KEYS, tenant.subdomain)

          settings = declared.slice(*TENANT_SETTINGS)
          apply_settings(tenant, settings) if settings.any?

          apply_logo(tenant, declared["logo"]) if declared["logo"].present?
          apply_captcha(tenant, declared["captcha"]) if declared.key?("captcha")
          apply_policy(tenant, declared["policy"]) if declared.key?("policy")
          Array(declared["policies"]).each { |key, policy| apply_named_policy(key, policy || {}) }
          Array(declared["mail_templates"]).each { |kind, template| apply_mail_template(kind, template || {}) }
          Array(declared["senders"]).each { |key, sender| apply_sender(key, sender || {}) }
          Array(declared["providers"]).each { |key, provider| apply_provider(key, provider || {}) }

          Array(declared["fields"]).each { |key, field| apply_field(key, field || {}) }

          people = managers(declared["managers"]).filter_map { |email, manager| apply_manager(tenant, email, manager) }
          people += Array(declared["actors"]).filter_map { |nickname, actor| apply_actor(tenant, nickname, actor || {}) }
          Array(declared["groups"]).each { |key, group| apply_group(key, group || {}) }
          registered = Array(declared["apps"]).filter_map { |key, app| apply_app(tenant, key, app || {}) }

          people + registered
        end

        def apply_field(key, declared)
          known!(declared, FIELD_KEYS, "field #{key}")

          field = ProfileField.find_or_initialize_by(key: key.to_s)
          field.assign_attributes(declared)
          field.name = key.to_s.humanize if field.name.blank?
          field.save!
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "field #{key}: #{e.record.errors.full_messages.to_sentence}"
        end

        def describe_person(actor, declared)
          raise Invalid, "#{named(actor)}: fields must be a mapping" unless declared["fields"].nil? || declared["fields"].is_a?(Hash)

          actor.fill_profile(declared["fields"]) if declared["fields"].present?
          actor.assign_attributes(declared.slice(*POSIX_KEYS))
          actor.save! if actor.changed?

          Array(declared["ssh_keys"]).each do |text|
            held = SshKey.add!(actor: actor, text: text)
            Event.record!(Event::SSH_KEY_ADDED, actor: actor, by: nil, name: held.name, fingerprint: held.fingerprint, declared: true)
          rescue SshKey::Refused => e
            raise Invalid, "#{named(actor)}: #{e.message}" unless e.reason == "held"
          end
        end

        def apply_policy(tenant, declared)
          known!(declared, POLICY_KEYS, "policy")

          policy = tenant.sign_in_policy || SignInPolicy.find_by(key: "default") || SignInPolicy.default
          policy.assign_attributes(declared)
          policy.save!
          tenant.update!(sign_in_policy: policy) if tenant.sign_in_policy != policy
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "policy: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_named_policy(key, declared)
          known!(declared, POLICY_KEYS, "policy #{key}")

          policy = SignInPolicy.find_or_initialize_by(key: key.to_s)
          policy.assign_attributes(declared)
          policy.name ||= key.to_s.humanize
          policy.save!
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "policy #{key}: #{e.record.errors.full_messages.to_sentence}"
        end

        def managers(declared)
          case declared
          when nil then {}
          when Array then declared.to_h { |email| [ email.to_s, {} ] }
          when Hash then declared.to_h { |email, manager| [ email.to_s, manager || {} ] }
          else raise Invalid, "managers must be a list of emails, or a mapping from each email to its settings"
          end
        end

        def apply_manager(tenant, email, declared)
          known!(declared, MANAGER_KEYS, "manager #{email}")

          actor = Actor.locate(email)

          if actor.nil?
            actor = Actor.invite!(email: email, nickname: declared["nickname"] || nickname_from(email),
                                  scopes: Scopes::STANDARD + [ Scopes::MANAGE ])
            Event.record!(Event::ACCOUNT_CREATED, actor: actor, by: nil, declared: true)
          else
            actor.grant!(Scopes::MANAGE)
          end

          describe_person(actor, declared)
          settle_person(tenant, actor, declared)
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "manager #{email}: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_actor(tenant, nickname, declared)
          known!(declared, ACTOR_KEYS, "actor #{nickname}")

          actor = Actor.locate(nickname)

          if actor.nil?
            actor = Actor.invite!(nickname: nickname, email: declared["email"], scopes: declared["scopes"])
            Event.record!(Event::ACCOUNT_CREATED, actor: actor, by: nil, declared: true)
          else
            actor.update!(email: declared["email"]) if declared["email"].present? && actor.email.blank?
            actor.grant!(declared["scopes"]) if declared["scopes"].present?
          end

          describe_person(actor, declared)
          settle_person(tenant, actor, declared)
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "actor #{nickname}: #{e.record.errors.full_messages.to_sentence}"
        end

        def settle_person(tenant, actor, declared)
          seeded = seed_credentials(tenant, actor, declared)
          return seeded if seeded || actor.activated?

          open = Invitation.where(actor_id: actor.id).live.order(:expires_at).last
          return "#{tenant.subdomain}: #{named(actor)} holds an invitation until #{open.expires_at.to_fs(:long)}." if open

          invitation = Invitation.open!(actor: actor)
          Event.record!(Event::INVITATION_SENT, actor: actor, by: nil, email: actor.email, declared: true)

          "#{tenant.subdomain}: #{named(actor)} sets a password at #{invitation_link(tenant, invitation)} within " \
            "#{ActiveSupport::Duration.build(Invitation.lifetime(tenant)).inspect}. The link is not shown again."
        end

        def seed_credentials(tenant, actor, declared)
          password = secret_from(declared, "password", actor)
          otp_secret = secret_from(declared, "otp_secret", actor)
          granted = []

          if password && !actor.activated?
            if Tenant.pins_origin? && tenant.public_origin.nil?
              raise Invalid, "#{named(actor)} has a seeded password, so set config.masks.public_origin_template to " \
                             "the address masks answers at, which is what the setup screen would have kept"
            end

            refusal = Passwords.refusal(password, SignInPolicy.for(tenant: tenant))
            raise Invalid, "manager #{actor.email}: the sign-in policy refuses the seeded password (#{refusal})" if refusal

            actor.activate!(password, verifying_email: true)
            tenant.set_up!
            granted << "the seeded password"
          end

          if otp_secret && !actor.second_factor?
            ROTP::Base32.decode(otp_secret)
            actor.update!(otp_secret: otp_secret, otp_enabled_at: Time.current)
            granted << "the seeded authenticator app"
          end

          return nil if granted.empty?

          "#{tenant.subdomain}: #{named(actor)} signs in with #{granted.to_sentence}."
        rescue ROTP::Base32::Base32Error
          raise Invalid, "#{named(actor)}: otp_secret is not base32"
        end

        def secret_from(declared, key, actor)
          return declared[key] if declared[key].present?

          variable = declared["#{key}_env"]
          return nil if variable.blank?

          ENV[variable].presence || raise(Invalid, "#{variable} holds no #{key.tr('_', ' ')} for #{named(actor)}")
        end

        def named(actor)
          actor.email.presence || actor.identifier
        end

        def nickname_from(email)
          local = email.to_s.split("@").first.to_s.downcase.gsub(/[^a-z0-9._-]/, "").sub(/\A[._-]+/, "")

          local.presence || raise(Invalid, "manager #{email} needs a nickname, because none can be made from the address")
        end

        def invitation_link(tenant, invitation)
          origin = tenant.public_origin
          return invitation.url(origin) if origin.present?

          mount = WellKnown.mount_paths(::Rails.application.routes).first.to_s

          "#{mount}/#{Invitation.path}/#{invitation.secret}"
        end

        def apply_settings(tenant, settings)
          PINS.each do |key, (pinned, variable)|
            raise Invalid, "#{tenant.subdomain}: #{variable} pins #{key.humanize.downcase} here" if settings.key?(key) && tenant.public_send(pinned)
          end

          if settings.key?("dynamic_client_scopes")
            reserved = Scopes.reserved(settings["dynamic_client_scopes"])
            raise Invalid, "#{tenant.subdomain}: #{Scopes.join(reserved)} may not be offered to dynamic registration" if reserved.any?

            settings["dynamic_client_scopes"] = Scopes.join(settings["dynamic_client_scopes"]).presence
          end

          if settings.key?("risky_networks")
            listed = Array(settings["risky_networks"]).join(" ").split(/[\s,]+/).compact_blank
            unreadable = listed.reject { |range| Risk.networks(range).any? }
            raise Invalid, "#{tenant.subdomain}: risky_networks names #{unreadable.join(', ')}, which cannot be read" if unreadable.any?

            settings["risky_networks"] = listed.join("\n").presence
          end

          %w[suspend_after delete_after event_retention_days key_rotation_days].each do |days|
            settings[days] = settings[days].to_i.nonzero? if settings.key?(days) && !settings[days].nil?
          end

          tenant.update!(settings)
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "#{tenant.subdomain}: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_logo(tenant, path)
          file = ::Rails.root.join(path.to_s)
          raise Invalid, "#{tenant.subdomain}: logo #{path} is not a file" unless file.file?

          TenantLogo.store!(tenant, file.binread)
        rescue Pictures::Unreadable => e
          raise Invalid, "#{tenant.subdomain}: logo #{path}: #{e.message}"
        end

        def apply_captcha(tenant, declared)
          if declared.nil?
            tenant.update!(captcha_service: nil, captcha_site_key: nil, captcha_secret: nil)
            return
          end

          known!(declared, CAPTCHA_KEYS, "captcha")

          service = Captcha.service_for(declared["service"]) ||
                    raise(Invalid, "captcha: there is no captcha service called #{declared['service']}")
          values = from_environment(declared, "the captcha")
          secret = values["secret"].presence || tenant.captcha_secret
          site_key = values["site_key"].to_s.presence

          raise Invalid, "captcha: #{service.service} needs a site_key and a secret" if site_key.nil? || secret.nil?

          tenant.update!(captcha_service: service.service, captcha_site_key: site_key, captcha_secret: secret)
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "captcha: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_mail_template(kind, declared)
          known!(declared, MAIL_TEMPLATE_KEYS, "mail template #{kind}")
          raise Invalid, "no email is called #{kind}" unless MailTemplate::KINDS.key?(kind.to_s)

          template = MailTemplate.for(kind.to_s) || MailTemplate.new(kind: kind.to_s)
          template.update!(subject: declared["subject"], message: declared["message"])
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "mail template #{kind}: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_sender(key, declared)
          known!(declared, SENDER_KEYS, "sender #{key}")

          klass = Sender.service_for(declared["service"]) || raise(Invalid, "sender #{key}: there is no sender for #{declared['service']}")
          sender = Sender.find_by(key: key.to_s) || klass.new(key: key.to_s)
          raise Invalid, "sender #{key} is #{sender.service}, and a sender keeps its service" unless sender.is_a?(klass)

          sender.name = declared["name"] if declared.key?("name")
          sender.name ||= key.to_s.humanize
          sender.configure(from_environment(declared["config"], "sender #{key}"))
          sender.primary = declared.key?("primary") ? declared["primary"] : (sender.primary || Sender.primary(klass.kind).nil?)
          sender.save!
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "sender #{key}: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_provider(key, declared)
          known!(declared, PROVIDER_KEYS, "provider #{key}")

          values = from_environment(declared, "provider #{key}")
          provider = Provider.find_or_initialize_by(key: key.to_s)

          if provider.new_record? && values["preset"].present?
            preset = ProviderPreset.find(values["preset"]) || raise(Invalid, "provider #{key}: there is no preset named #{values['preset']}")
            provider.assign_attributes(preset.attributes(values["preset_values"] || {}))
          end

          provider.assign_attributes(values.except("preset", "preset_values", "scopes", "email_domains", "signup_scopes", "delegated_scopes"))
          provider.name ||= key.to_s.humanize
          provider.scopes = Scopes.join(values["scopes"]) if values.key?("scopes")
          provider.email_domains = ProviderDomains.join(values["email_domains"]) if values.key?("email_domains")
          provider.signup_scopes = Scopes.join(values["signup_scopes"]) if values.key?("signup_scopes")
          provider.delegated_scopes = Scopes.join(values["delegated_scopes"]) if values.key?("delegated_scopes")

          Federation::Discovery.fill(provider)
          provider.save!
        rescue ProviderPreset::Unusable, Provider::Untrusted, Provider::Refused, Provider::Unreachable => e
          raise Invalid, "provider #{key}: #{e.message}"
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "provider #{key}: #{e.record.errors.full_messages.to_sentence}"
        end

        def from_environment(declared, where)
          (declared || {}).to_h.each_with_object({}) do |(key, value), held|
            key = key.to_s

            if key.end_with?("_env")
              variable = value.to_s
              held[key.delete_suffix("_env")] = ENV[variable].presence ||
                                                raise(Invalid, "#{variable} holds no #{key.delete_suffix('_env').tr('_', ' ')} for #{where}")
            else
              held[key] = value unless value.nil?
            end
          end
        end

        def apply_group(key, declared)
          group = Group.find_or_initialize_by(key: key)
          group.gid_number = declared["gid_number"] if declared["gid_number"]
          group.update!(name: declared["name"] || group.name || key.to_s.humanize)

          Array(declared["members"]).each do |identifier|
            actor = Actor.locate(identifier) || raise(Invalid, "group #{key} names #{identifier}, who has no account")
            group.add!(actor)
          end
        rescue ActiveRecord::RecordInvalid => e
          raise Invalid, "group #{key}: #{e.record.errors.full_messages.to_sentence}"
        end

        def apply_app(tenant, key, declared)
          known!(declared, APP_KEYS, "app #{key}")

          preset = declared["preset"] && (AppPreset.find(declared["preset"]) || raise(Invalid, "app #{key} names no preset called #{declared['preset']}"))
          client = Client.find_or_initialize_by(client_id: (declared["client_id"] || key).to_s)
          created = client.new_record?

          client.assign_attributes(described(preset, key, declared).merge(dynamic: false, approved_at: client.approved_at || Time.current))
          configure_client(key, client, declared.slice(*CLIENT_SETTINGS))
          client.manage_roles = Scopes.join(declared["manage_roles"]).presence if declared.key?("manage_roles")

          if declared.key?("sign_in_policy")
            policy = declared["sign_in_policy"]
            client.sign_in_policy = policy.blank? ? nil : SignInPolicy.find_by(key: policy.to_s) ||
                                                          raise(Invalid, "app #{key} names the policy #{policy}, which the file does not declare")
          end
          secret = secret_for(client, declared)
          client.save!

          Event.record!(created ? Event::CLIENT_CREATED : Event::CLIENT_UPDATED, client: client, name: client.name, declared: true)

          "#{tenant.subdomain}: #{client.name} has the client secret #{secret}. It is not shown again." if secret
        rescue ActiveRecord::RecordInvalid, AppPreset::Unusable => e
          raise Invalid, "app #{key}: #{e.message}"
        end

        def configure_client(key, client, settings)
          return if settings.empty?

          if settings.key?("token_endpoint_auth_method") && client.persisted? &&
             ((client.attribute_in_database(:token_endpoint_auth_method) == "none") != (settings["token_endpoint_auth_method"] == "none"))
            raise Invalid, "app #{key}: a public client stays public, and a confidential one stays confidential"
          end

          %w[consent_lifetime].each { |field| settings[field] = settings[field].to_i.nonzero? if settings.key?(field) }
          settings["required_scopes"] = Scopes.join(settings["required_scopes"]) if settings.key?("required_scopes")

          client.assign_attributes(settings)
          client.response_types = client.default_response_types if settings.key?("grant_types")
        end

        def described(preset, key, declared)
          url = declared["url"].to_s.strip.delete_suffix("/").presence

          held = {
            name: declared["name"] || preset&.name || key.to_s,
            client_uri: url,
            redirect_uris: declared["redirect_uris"] || (preset ? preset.redirect_uris(base: url, name: declared["slug"]) : []),
            allowed_scopes: Scopes.join(declared["scopes"] || preset&.scopes || %w[openid profile email]),
            allowed_groups: Array(declared["allowed_groups"]),
            access_token_lifetime: declared["access_token_lifetime"],
            refresh_token_lifetime: declared["refresh_token_lifetime"],
            refresh_token_absolute_lifetime: declared["refresh_token_absolute_lifetime"],
            consent_required: false
          }

          return held.merge(protocol: Client::FORWARD, grant_types: [], response_types: [], token_endpoint_auth_method: "none") if preset&.forward?

          held.merge(grant_types: %w[authorization_code refresh_token],
                     response_types: Client.response_types_for(%w[authorization_code]),
                     token_endpoint_auth_method: Client::DEFAULT_AUTH_METHOD)
        end

        def secret_for(client, declared)
          return nil unless client.secret?

          named = declared["client_secret_env"]

          if named
            value = ENV[named].presence || raise(Invalid, "#{named} holds no secret for #{client.client_id}")
            client.secret!(value) unless client.authenticate_secret(value)
            return nil
          end

          client.issue_secret! if client.secret_digest.blank?
        end

        def known!(declared, keys, where)
          raise Invalid, "#{where} must be a mapping" unless declared.is_a?(Hash)

          unknown = declared.keys.map(&:to_s) - keys
          raise Invalid, "#{where} names #{unknown.join(', ')}, which masks does not read" if unknown.any?
        end
    end
  end
end
