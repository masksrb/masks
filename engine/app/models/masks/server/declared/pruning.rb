module Masks
  module Server
    class Declared
      module Pruning
        ORDER = %w[apps event_streams ldap_credentials groups domains providers organizations senders policies
                   mail_templates fields].freeze

        private

          def prune
            return unless prune?

            ORDER.each { |section| send("prune_#{section}") unless declared[section].nil? }
          end

          def named_in(section)
            entries(section).keys.map { |key| key.to_s.downcase }
          end

          def unnamed(records, section, by: :key)
            listed = named_in(section)

            records.to_a.reject { |record| listed.include?(record.public_send(by).to_s.downcase) }
          end

          def prune_apps
            named = entries("apps").flat_map { |key, app| (app || {})["client_id"] || key }.map(&:to_s)

            Client.active.where(dynamic: false, enrolled_by_id: nil, metadata_expires_at: nil, handshake_return_to: nil)
                  .where.not(client_id: named + [ Client::CONSOLE_ID ]).find_each do |client|
              archive(client, "app #{client.client_id}", Event::CLIENT_ARCHIVED, client: client, name: client.name)
            end
          end

          def prune_event_streams
            unnamed(EventStream.active, "event_streams").each do |stream|
              archive(stream, "event stream #{stream.key}", Event::STREAM_ARCHIVED, stream: stream.key)
            end
          end

          def prune_ldap_credentials
            unnamed(LdapCredential.live, "ldap_credentials", by: :label).each do |credential|
              credential.consume!
              gone("LDAP credential #{credential.label} is revoked", Event::LDAP_CREDENTIAL_REVOKED, label: credential.label)
            end
          end

          def prune_groups
            unnamed(Group.all, "groups").each do |group|
              group.destroy!
              gone("group #{group.key} is deleted", Event::GROUP_DELETED, group: group.key)
            end
          end

          def prune_domains
            unnamed(DomainClaim.all, "domains", by: :domain).each do |claim|
              if tenant.reload.covering_claim&.id == claim.id
                next tell("the file does not name #{claim.domain}, and it stays because sign-in is served from #{tenant.custom_host}.")
              end

              claim.destroy!
              tenant.domain_claims.reset
              gone("domain #{claim.domain} is released", Event::DOMAIN_RELEASED, domain: claim.domain, reason: "released")
            end
          end

          def prune_providers
            unnamed(Provider.active, "providers").each do |provider|
              archive(provider, "provider #{provider.key}", Event::PROVIDER_ARCHIVED, provider: provider.key, name: provider.name)
            end
          end

          def prune_organizations
            unnamed(Organization.active, "organizations").each do |organization|
              naming("organization #{organization.key}") { organization.archive!(by: Current.actor) }
              gone("organization #{organization.key} is archived", Event::ORGANIZATION_ARCHIVED, organization: organization.key)
            end
          end

          def prune_senders
            unnamed(Sender.active, "senders").each do |sender|
              sender.primary = false
              archive(sender, "sender #{sender.key}", Event::SENDER_ARCHIVED, sender: sender.key, service: sender.service)
            end
          end

          def prune_policies
            unnamed(SignInPolicy.active, "policies").each do |policy|
              if tenant.sign_in_policy_id == policy.id
                next if declared.key?("policy")

                next tell("the file does not name the policy #{policy.key}, and it stays because it is the tenant's default.")
              end

              if policy.clients.active.exists? || policy.organizations.active.exists?
                next tell("the file does not name the policy #{policy.key}, and it stays because an app or an organization uses it.")
              end

              archive(policy, "policy #{policy.key}", Event::SIGN_IN_POLICY_ARCHIVED, policy: policy.key, name: policy.name)
            end
          end

          def prune_mail_templates
            unnamed(MailTemplate.all, "mail_templates", by: :kind).each do |template|
              template.destroy!
              gone("mail template #{template.kind} is back to the built-in text", Event::MAIL_TEMPLATE_UPDATED, kind: template.kind)
            end
          end

          def prune_fields
            unnamed(ProfileField.all, "fields").each do |field|
              if Actor.where.not(profile_values: nil).pluck(:profile_values).any? { |values| values&.key?(field.key) }
                next tell("the file does not name the field #{field.key}, and it stays because accounts hold a value for it.")
              end

              field.destroy!
              gone("field #{field.key} is deleted", Event::PROFILE_FIELD_DELETED, key: field.key, name: field.name)
            end
          end

          def archive(record, where, action, **details)
            record.archived_at = Time.current
            naming(where) { record.save! }

            gone("#{where} is archived", action, **details)
          end

          def gone(text, action, **details)
            Event.record!(action, actor: nil, by: Current.actor, **details, declared: true)
            tell("the file no longer names it, so #{text}.")
          end
      end
    end
  end
end
