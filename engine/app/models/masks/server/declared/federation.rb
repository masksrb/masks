module Masks
  module Server
    class Declared
      module Federation
        VERIFICATION = /\A[A-Za-z0-9]{32,64}\z/

        private

          def apply_organization(key, given)
            where = "organization #{key}"
            known!(given, Keys::ORGANIZATION, where)

            organization = Organization.find_or_initialize_by(key: key)
            created = organization.new_record?
            start_over(organization, %w[roles sign_in_policy_id])
            organization.name = given["name"] if given.key?("name")
            organization.name ||= key.humanize
            organization.roles = Array(given["roles"]) if given.key?("roles")
            organization.sign_in_policy = named_policy(given["sign_in_policy"], where) if given.key?("sign_in_policy")
            revive(organization)

            naming(where) { organization.save! }
            Event.record!(Event::ORGANIZATION_CREATED, by: Current.actor, organization: key, declared: true) if created
          end

          def apply_provider(key, given)
            where = "provider #{key}"
            known!(given, Keys::PROVIDER, where)

            provider = Provider.find_or_initialize_by(key: key)
            values = source.resolve(given, where, held: %w[client_secret private_key].select { |name| provider[name].present? })

            start_over(provider, Keys::PROVIDER_SETTINGS + %w[organization_id])
            start_from_preset(provider, values, where)

            provider.assign_attributes(values.except("preset", "preset_values", "organization", "scopes", "email_domains",
                                                     "signup_scopes", "delegated_scopes"))
            provider.name ||= key.humanize
            provider.organization = named_organization(given["organization"], where) if given.key?("organization")
            provider.scopes = Scopes.join(values["scopes"]) if values.key?("scopes")
            provider.email_domains = ProviderDomains.join(values["email_domains"]) if values.key?("email_domains")
            provider.signup_scopes = Scopes.join(values["signup_scopes"]) if values.key?("signup_scopes")
            provider.delegated_scopes = Scopes.join(values["delegated_scopes"]) if values.key?("delegated_scopes")
            revive(provider)

            Masks::Server::Federation::Discovery.fill(provider)
            naming(where) { provider.save! }
          rescue ProviderPreset::Unusable, Provider::Untrusted, Provider::Refused, Provider::Unreachable => e
            raise Invalid, "#{where}: #{e.message}"
          end

          def start_from_preset(provider, values, where)
            return if values["preset"].blank? || !(provider.new_record? || source.whole?)

            preset = ProviderPreset.find(values["preset"]) || raise(Invalid, "#{where}: there is no preset named #{values['preset']}")
            return provider.preset = preset.key if values["protocol"].present?

            provider.assign_attributes(preset.attributes(values["preset_values"] || {}))
          end

          def apply_domain(domain, given)
            where = "domain #{domain}"
            known!(given, Keys::DOMAIN, where)

            claim = DomainClaim.find_or_initialize_by(domain: domain)
            created = claim.new_record?
            start_over(claim, %w[provider_id])
            claim.provider = named_provider(given["provider"], where) if given.key?("provider")
            claim.token = verification(given["verification"], where) if given["verification"].present?

            naming(where) { claim.save! }
            Event.record!(Event::DOMAIN_CLAIMED, by: Current.actor, domain: claim.domain, provider: claim.provider&.key, declared: true) if created

            prove(claim)
          end

          def verification(token, where)
            raise Invalid, "#{where}: masks makes the verification value of an imported domain itself" unless source.trusted?
            raise Invalid, "#{where}: verification is 32 to 64 letters and digits" unless token.to_s.match?(VERIFICATION)

            token.to_s
          end

          def prove(claim)
            return if claim.verified?

            if !source.whole? && checked(claim)
              Event.record!(Event::DOMAIN_VERIFIED, by: nil, domain: claim.domain)
              return tell("#{claim.domain} is proven.")
            end

            tell("#{claim.domain} is not proven yet. Publish a TXT record at #{claim.record_name} that holds #{claim.record_value}. masks checks every hour.",
                 preview: "#{claim.domain} needs a TXT record to prove it. Its value is shown once the file is imported.")
          rescue DomainClaim::Taken => e
            tell("#{e.message}.")
          end

          def checked(claim)
            DomainClaim.transaction(requires_new: true) { claim.check! }
          end
      end
    end
  end
end
