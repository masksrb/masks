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

      def actor(nickname, email: nil, scopes: nil, password: nil, password_env: nil, otp_secret: nil, otp_secret_env: nil)
        actors = @document["actors"] ||= {}
        actors[nickname.to_s] = stringify({ email: email, scopes: scopes, password: password, password_env: password_env,
                                            otp_secret: otp_secret, otp_secret_env: otp_secret_env }.compact)
      end

      def policy(**values)
        @document["policy"] = stringify(values)
      end

      def group(key, name: nil, members: [])
        groups = @document["groups"] ||= {}
        groups[key.to_s] = stringify({ name: name, members: Array(members).map(&:to_s) }.compact)
      end

      def client(key, **attributes)
        clients = @document["apps"] ||= {}
        clients[key.to_s] = stringify(attributes)
      end

      private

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
