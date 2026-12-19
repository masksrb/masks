module Masks
  module Server
    class Seeds
      def self.apply!(&block)
        Tenant.declare! if Tenant.declared.any?

        Declared.new(declare(&block)).apply!
      end

      def self.declare(&block)
        seeds = new
        seeds.instance_exec(&block)
        seeds.document
      end

      attr_reader :document

      def initialize
        @document = {}
      end

      def tenant(subdomain, &block)
        nested = @document["tenants"] ||= {}
        nested[subdomain.to_s] = self.class.declare(&block)
      end

      def settings(**values)
        @document.merge!(stringify(values))
      end

      def manager(email, nickname: nil, password: nil, password_env: nil, otp_secret: nil, otp_secret_env: nil)
        managers = @document["managers"] ||= {}
        managers[email.to_s] = stringify({ nickname: nickname, password: password, password_env: password_env,
                                           otp_secret: otp_secret, otp_secret_env: otp_secret_env }.compact)
      end

      def logo(path)
        @document["logo"] = path.to_s
      end

      def captcha(service, site_key:, secret: nil, secret_env: nil)
        @document["captcha"] = stringify({ service: service, site_key: site_key, secret: secret, secret_env: secret_env }.compact)
      end

      def mail_template(kind, subject: nil, message: nil)
        templates = @document["mail_templates"] ||= {}
        templates[kind.to_s] = stringify({ subject: subject, message: message }.compact)
      end

      def sender(key, service:, name: nil, config: {}, primary: nil)
        senders = @document["senders"] ||= {}
        senders[key.to_s] = stringify({ service: service, name: name, config: stringify(config), primary: primary }.compact)
      end

      def provider(key, **values)
        providers = @document["providers"] ||= {}
        providers[key.to_s] = stringify(values)
      end

      def actor(nickname, email: nil, scopes: nil, password: nil, password_env: nil, otp_secret: nil, otp_secret_env: nil)
        actors = @document["actors"] ||= {}
        actors[nickname.to_s] = stringify({ email: email, scopes: scopes, password: password, password_env: password_env,
                                            otp_secret: otp_secret, otp_secret_env: otp_secret_env }.compact)
      end

      def policy(key = nil, **values)
        return @document["policy"] = stringify(values) if key.nil?

        policies = @document["policies"] ||= {}
        policies[key.to_s] = stringify(values)
      end

      def group(key, name: nil, members: [], **values)
        groups = @document["groups"] ||= {}
        groups[key.to_s] = stringify({ name: name, members: Array(members).map(&:to_s), **values }.compact)
      end

      def organization(key, **values) = place("organizations", key, values)
      def domain(name, **values) = place("domains", name, values)
      def field(key, **values) = place("fields", key, values)
      def ldap_credential(label, **values) = place("ldap_credentials", label, values)
      def event_stream(key, **values) = place("event_streams", key, values)

      def client(key, **attributes)
        clients = @document["apps"] ||= {}
        clients[key.to_s] = stringify(attributes)
      end

      private

        def place(section, key, values)
          (@document[section] ||= {})[key.to_s] = stringify(values)
        end

        def stringify(values)
          values.to_h.transform_keys(&:to_s).transform_values do |value|
            case value
            when Symbol then value.to_s
            when Array then value.map { |item| item.is_a?(Symbol) ? item.to_s : item }
            else value
            end
          end
        end
    end
  end
end
