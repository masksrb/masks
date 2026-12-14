module Masks
  module Server
    class Captcha
      class Unreachable < StandardError; end

      Verdict = Data.define(:passed, :hostname)

      DIRECTIVES = %i[script frame connect style image].freeze
      LONGEST = 8.kilobytes

      class << self
        attr_writer :label, :site_key_label, :secret_label, :signup_url

        def label
          @label || service.titleize
        end

        def site_key_label
          @site_key_label || "Site key"
        end

        def secret_label
          @secret_label || "Secret key"
        end

        def signup_url
          @signup_url || ancestral(:signup_url).to_s
        end

        def service
          name.demodulize.underscore
        end

        def hosts(**directives)
          @hosts = directives.to_h { |directive, listed| [ directive, Array(listed) ] } if directives.any?

          held = @hosts || ancestral(:hosts) || {}

          DIRECTIVES.to_h { |directive| [ directive, held.fetch(directive, []) ] }
        end

        def ancestral(setting)
          superclass.public_send(setting) if superclass < Captcha
        end

        def services
          [
            Captchas::Turnstile, Captchas::Hcaptcha, Captchas::Recaptcha, Captchas::RecaptchaScore,
            Captchas::FriendlyCaptcha, Captchas::FriendlyCaptchaEu, Captchas::Mtcaptcha, Captchas::Prosopo
          ]
        end

        def service_for(name)
          services.find { |klass| klass.service == name.to_s }
        end

        def for(tenant)
          klass = tenant&.captcha_service && service_for(tenant.captcha_service)

          return nil if klass.nil? || tenant.captcha_site_key.blank? || tenant.captcha_secret.blank?

          klass.new(site_key: tenant.captcha_site_key, secret: tenant.captcha_secret)
        end

        def hosts_for(tenant)
          self.for(tenant)&.class&.hosts || Captcha.hosts
        end
      end

      attr_reader :site_key

      def initialize(site_key:, secret:)
        @site_key = site_key
        @secret = secret
      end

      def as_json(*)
        { "service" => self.class.service, "siteKey" => site_key }
      end

      def passes?(token, ip_address:, host:, action:)
        return false if token.to_s.bytesize > LONGEST

        verdict = verify(token.to_s, ip_address: ip_address, action: action)

        verdict.passed == true && same_host?(verdict.hostname, host)
      end

      private

        attr_reader :secret

        def verify(token, ip_address:, action:)
          raise NotImplementedError
        end

        def same_host?(answered, host)
          return true if answered.blank? || host.blank?

          answered = URI(answered).host if answered.to_s.include?("://")

          answered.to_s.split(":").first.to_s.casecmp?(host.to_s)
        rescue URI::InvalidURIError
          false
        end

        def post_form(url, form, headers = {})
          send_post(url, URI.encode_www_form(form.compact), headers.merge("Content-Type" => "application/x-www-form-urlencoded"))
        end

        def post_json(url, payload, headers = {})
          send_post(url, payload.compact.to_json, headers.merge("Content-Type" => "application/json"))
        end

        def send_post(url, body, headers)
          uri = URI(url)
          held = Net::HTTP::Post.new(uri, headers.merge("Accept" => "application/json"))
          held.body = body

          reach { Outbound.request!(uri, held) }
        end

        def get(url)
          uri = URI(url)

          reach { Outbound.request!(uri, Net::HTTP::Get.new(uri, "Accept" => "application/json")) }
        end

        def reach
          response = yield

          raise Unreachable, "#{self.class.label} answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)

          parsed = JSON.parse(Outbound.body(response))
          parsed.is_a?(Hash) ? parsed : {}
        rescue JSON::ParserError
          raise Unreachable, "#{self.class.label} answered with something other than JSON"
        rescue Outbound::Refused, IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, SocketError => error
          raise Unreachable, "#{self.class.label} could not be reached: #{error.message}"
        end
    end
  end
end
