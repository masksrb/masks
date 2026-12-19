module Masks
  module Server
    class Declared
      class Applier
        include Settings
        include Messages
        include Federation
        include People
        include Apps
        include Pruning

        attr_reader :tenant, :declared, :source

        def initialize(tenant, declared, source)
          @tenant = tenant
          @declared = declared
          @source = source
        end

        def apply!
          known!(declared, Keys::TENANT, tenant.subdomain)
          raise Invalid, "prune works only in the file MASKS_CONFIG names" if source.whole? && declared.key?("prune")

          ApplicationRecord.transaction(requires_new: true) do
            apply_settings
            apply_logo
            apply_captcha
            each_in("policies") { |key, policy| apply_named_policy(key, policy) }
            apply_default_policy
            each_in("mail_templates") { |kind, template| apply_mail_template(kind, template) }
            each_in("senders") { |key, sender| apply_sender(key, sender) }
            each_in("organizations") { |key, organization| apply_organization(key, organization) }
            each_in("providers") { |key, provider| apply_provider(key, provider) }
            each_in("domains") { |domain, claim| apply_domain(domain, claim) }
            apply_custom_host
            each_in("fields") { |key, field| apply_field(key, field) }
            apply_people
            apply_groups
            each_in("apps") { |key, app| apply_app(key, app) }
            each_in("ldap_credentials") { |label, credential| apply_ldap_credential(label, credential) }
            each_in("event_streams") { |key, stream| apply_event_stream(key, stream) }
            prune
          end
        end

        private

          def each_in(section)
            entries(section).each { |key, value| yield key.to_s, value || {} }
          end

          def entries(section)
            held = declared[section] || {}
            raise Invalid, "#{section} must be a mapping" unless held.is_a?(Hash)

            held
          end

          def known!(given, keys, where)
            raise Invalid, "#{where} must be a mapping" unless given.is_a?(Hash)

            unknown = given.keys.map(&:to_s) - keys
            raise Invalid, "#{where} names #{unknown.join(', ')}, which masks does not read" if unknown.any?
          end

          def naming(where)
            yield
          rescue ActiveRecord::RecordInvalid => e
            raise Invalid, "#{where}: #{e.record.errors.full_messages.to_sentence}"
          end

          def tell(text, preview: text)
            source.announce("#{tenant.subdomain}: #{text}", preview: preview)
          end

          def remark(text)
            tell(text) if source.whole?
          end

          def prune?
            declared["prune"] == true
          end

          def start_over(record, columns)
            record.assign_attributes(record.class.new.attributes.slice(*columns).deep_dup) if source.whole?
          end

          def revive(record)
            record.archived_at = nil if source.whole? || prune?
          end

          def named_policy(key, where)
            return nil if key.blank?

            SignInPolicy.find_by(key: key.to_s) || raise(Invalid, "#{where} names the policy #{key}, which the file does not declare")
          end

          def named_provider(key, where)
            return nil if key.blank?

            Provider.find_by(key: key.to_s) || raise(Invalid, "#{where} names the provider #{key}, which the file does not declare")
          end

          def named_organization(key, where)
            return nil if key.blank?

            Organization.find_by(key: key.to_s) || raise(Invalid, "#{where} names the organization #{key}, which the file does not declare")
          end
      end
    end
  end
end
