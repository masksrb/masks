module Masks
  module Server
    class Declared
      module Settings
        PINS = {
          "named_by" => [ :names_pinned?, "MASKS_NAMED_BY" ],
          "dynamic_registration" => [ :registration_pinned?, "MASKS_DYNAMIC_REGISTRATION" ],
          "pkce_required" => [ :pkce_pinned?, "MASKS_PKCE_REQUIRED" ],
          "browsers_only" => [ :browsers_pinned?, "MASKS_BROWSERS_ONLY" ],
          "blocked_agents" => [ :agents_pinned?, "MASKS_BLOCKED_AGENTS" ]
        }.freeze
        EMBEDDED = %r{\Adata:image/[a-z]+;base64,}

        private

          def apply_settings
            settings = unpinned(declared.slice(*Keys::TENANT_SETTINGS))
            return if settings.empty?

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

            naming(tenant.subdomain) { tenant.update!(settings) }
          end

          def unpinned(settings)
            PINS.each do |key, (pinned, variable)|
              next unless settings.key?(key) && tenant.public_send(pinned)
              raise Invalid, "#{tenant.subdomain}: #{variable} pins #{key.humanize.downcase} here" unless source.whole?

              settings = settings.except(key)
              tell("#{variable} pins #{key.humanize.downcase} here, so the file's value is left out.")
            end

            settings
          end

          def apply_logo
            logo = declared["logo"].presence&.to_s
            return if logo.nil?

            bytes = logo.match?(EMBEDDED) ? Base64.strict_decode64(logo.sub(EMBEDDED, "").gsub(/\s/, "")) : logo_at(logo)
            TenantLogo.store!(tenant, bytes)
          rescue Pictures::Unreadable, ArgumentError => e
            raise Invalid, "#{tenant.subdomain}: the logo cannot be read: #{e.message}"
          end

          def logo_at(path)
            raise Invalid, "#{tenant.subdomain}: an imported logo is an image inside the file, and never a path" unless source.trusted?

            file = ::Rails.root.join(path)
            raise Invalid, "#{tenant.subdomain}: logo #{path} is not a file" unless file.file?

            file.binread
          end

          def apply_captcha
            return unless declared.key?("captcha")

            given = declared["captcha"]
            return tenant.update!(captcha_service: nil, captcha_site_key: nil, captcha_secret: nil) if given.nil?

            known!(given, Keys::CAPTCHA, "captcha")

            service = Captcha.service_for(given["service"]) ||
                      raise(Invalid, "captcha: there is no captcha service called #{given['service']}")
            kept = tenant.captcha_secret if tenant.captcha_service == service.service || !source.whole?
            values = source.resolve(given, "the captcha", held: kept.present? ? %w[secret] : [])
            return if values["secret"] == Source::UNFILLED

            secret = values["secret"].presence || kept
            site_key = values["site_key"].to_s.presence

            raise Invalid, "captcha: #{service.service} needs a site_key and a secret" if site_key.nil? || secret.nil?

            naming("captcha") { tenant.update!(captcha_service: service.service, captcha_site_key: site_key, captcha_secret: secret) }
          end

          def apply_default_policy
            if declared.key?("policy") && declared.key?("sign_in_policy")
              raise Invalid, "#{tenant.subdomain}: use policy to write the tenant's policy here, or sign_in_policy to name one under policies"
            end

            apply_policy(declared["policy"]) if declared.key?("policy")
            choose_policy(declared["sign_in_policy"]) if declared.key?("sign_in_policy")
          end

          def apply_policy(given)
            known!(given, Keys::POLICY, "policy")

            policy = tenant.sign_in_policy || SignInPolicy.find_by(key: "default") || SignInPolicy.default

            naming("policy") do
              policy.update!(policy_settings(given))
              tenant.update!(sign_in_policy: policy) if tenant.sign_in_policy != policy
            end
          end

          def policy_settings(given)
            return given if given["signup_scopes"].nil?

            given.merge("signup_scopes" => Scopes.join(given["signup_scopes"]))
          end

          def choose_policy(key)
            policy = named_policy(key, "sign_in_policy")
            raise Invalid, "sign_in_policy: #{policy.name} is archived" if policy&.archived?
            raise Invalid, "sign_in_policy: #{policy.name} offers no password or passkey, so managers could not sign in with it" if policy && !policy.local?

            naming("sign_in_policy") { tenant.update!(sign_in_policy: policy) }
          end

          def apply_named_policy(key, given)
            known!(given, Keys::POLICY, "policy #{key}")

            policy = SignInPolicy.find_or_initialize_by(key: key)
            start_over(policy, Keys::POLICY_SETTINGS)
            policy.assign_attributes(policy_settings(given))
            policy.name ||= key.humanize
            revive(policy)

            naming("policy #{key}") { policy.save! }
          end

          def apply_custom_host
            return unless declared.key?("custom_host")

            was = tenant.custom_host
            tenant.domain_claims.reset
            tenant.custom_host = declared["custom_host"]
            return unless tenant.custom_host_changed?

            if tenant.custom_host && !Tenant.own_domain?(tenant.custom_host) && tenant.covering_claim.nil?
              wanted = tenant.custom_host
              tenant.custom_host = was
              return tell("sign-in is not served from #{wanted} yet, because this tenant has not proven a domain that covers it.")
            end

            naming("custom_host") { tenant.save! }

            if tenant.custom_host
              Event.record!(Event::CUSTOM_DOMAIN_SERVED, by: Current.actor, host: tenant.custom_host, was: was, declared: true)
            else
              Event.record!(Event::CUSTOM_DOMAIN_STOPPED, by: Current.actor, host: was, reason: "stopped", declared: true)
            end
          end
      end
    end
  end
end
