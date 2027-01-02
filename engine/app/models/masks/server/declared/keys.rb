module Masks
  module Server
    class Declared
      module Keys
        SERVER = %w[tenants limits].freeze
        CREDENTIALS = %w[password password_env otp_secret otp_secret_env].freeze
        POSIX = %w[uid_number gid_number home_directory login_shell].freeze
        DESCRIBED = (%w[fields ssh_keys] + POSIX).freeze
        TENANT_SETTINGS = (%w[name accent_color background_color named_by dynamic_registration dynamic_client_scopes signing_algorithm
                              pkce_required browsers_only blocked_agents suspend_after delete_after event_retention_days
                              risky_networks key_rotation_days ldap_enabled ldap_password_only
                              ldap_posix] +
                           Tenant::LINK_LIFETIMES.keys.map(&:to_s)).freeze
        SECTIONS = %w[policies mail_templates senders organizations providers domains fields managers actors groups apps
                      ldap_credentials event_streams].freeze
        TENANT = (TENANT_SETTINGS + %w[prune logo custom_host captcha policy sign_in_policy] + SECTIONS).freeze

        CAPTCHA = %w[service site_key secret secret_env].freeze
        MAIL_TEMPLATE = %w[subject message].freeze
        SENDER = %w[service name config primary].freeze
        ORGANIZATION = %w[name roles sign_in_policy].freeze
        DOMAIN = %w[provider verification].freeze
        FIELD = %w[name description multiple self_service].freeze
        GROUP = %w[name members gid_number source rule provider upstream_group parent_labels].freeze
        LDAP_CREDENTIAL = %w[app secret secret_env secret_digest].freeze
        EVENT_STREAM = %w[name url actions organization secret secret_env].freeze

        PROVIDER_SETTINGS = %w[authorization_url token_url client_id userinfo_url emails_url scopes authorize_params claims
                               subject_claim issuer jwks_uri token_auth_method response_mode team_id key_id idp_entity_id
                               idp_sso_url idp_certificates metadata_url name_id_format role trusts_email receives_signals
                               email_domains signup_scopes delegates delegated_scopes delegation_params resource_url
                               registration_url role_claim role_map unmapped_role].freeze
        PROVIDER = (%w[name preset preset_values protocol organization client_secret client_secret_env private_key
                       private_key_env] + PROVIDER_SETTINGS).freeze

        MANAGER = (%w[nickname] + CREDENTIALS + DESCRIBED).freeze
        ACTOR = (%w[email scopes] + CREDENTIALS + DESCRIBED).freeze

        POLICY_SETTINGS = %w[signup nickname email email_verified phone phone_verified password_minimum password_required
                             refuse_common_passwords refuse_breached_passwords first_factors second_factors
                             second_factor_required apps_require_second_factor proof_of_work captcha risk_step_up_at
                             risk_refuse_at session_lifetime session_idle_timeout email_domains providers confirmation
                             hidden signup_scopes passkey_attestation passkey_models refuse_compromised_passkeys
                             accepts].freeze
        POLICY = (%w[name] + POLICY_SETTINGS).freeze

        APP_SETTINGS = %w[grant_types post_logout_redirect_uris resources required_scopes subject_type
                          dpop_bound_access_tokens sector_identifier_uri backchannel_logout_uri
                          backchannel_logout_session_required require_pushed_authorization_requests jwks jwks_uri
                          require_signed_request_object token_endpoint_auth_method id_token_signed_response_alg
                          access_token_signed_response_alg
                          saml_entity_id saml_certificate saml_name_id_format saml_requests_signed saml_idp_initiated
                          saml_attributes released_fields saml_slo_url consent_required app_passwords forward_auth_rules
                          logo_uri tos_uri policy_uri consent_lifetime authorization_details_types
                          authorization_details_schemas].freeze
        APP = (%w[preset url slug protocol name client_id client_secret client_secret_env client_secret_digest redirect_uris
                  scopes allowed_groups sign_in_policy access_token_lifetime refresh_token_lifetime
                  refresh_token_absolute_lifetime manage_roles] + APP_SETTINGS).freeze

        REFERENCE = {
          "server" => SERVER, "tenant" => TENANT, "policy" => POLICY, "app" => APP, "provider" => PROVIDER,
          "organization" => ORGANIZATION, "domain" => DOMAIN, "group" => GROUP, "field" => FIELD, "manager" => MANAGER,
          "actor" => ACTOR, "ldap_credential" => LDAP_CREDENTIAL, "event_stream" => EVENT_STREAM, "sender" => SENDER,
          "mail_template" => MAIL_TEMPLATE, "captcha" => CAPTCHA
        }.freeze

        def self.problems_in(page)
          listed = page.split(/^## /).drop(1).to_h { |part| [ part.lines.first.strip.downcase, part.scan(/^\| `([a-z_]+)` \|/).flatten ] }

          REFERENCE.flat_map do |section, keys|
            found = listed["#{section.tr('_', ' ')} keys"] || []
            twice = found.tally.select { |_, count| count > 1 }.keys

            (keys - found).map { |key| "#{section}: #{key} is read by masks and missing from tenant-file.mdx" } +
              (found - keys).map { |key| "#{section}: #{key} is listed in tenant-file.mdx and read by nothing" } +
              twice.map { |key| "#{section}: #{key} is listed twice in tenant-file.mdx" }
          end
        end
      end
    end
  end
end
