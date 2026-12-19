module Masks
  module Server
    module Federation
      module Discovery
        PATH = "/.well-known/openid-configuration".freeze

        module_function

        def read(issuer)
          base = issuer.to_s.strip.chomp("/")
          uri = URI.parse(base)

          raise Provider::Unreachable, "#{base} is not an absolute URL" unless uri.is_a?(URI::HTTP) && uri.host.present?

          document = Http.new(base).get("#{base}#{PATH}")

          unless document["issuer"].to_s.chomp("/") == base
            raise Provider::Untrusted, "the document at #{base} announces itself as #{document['issuer'].presence || 'nothing'}"
          end

          document
        rescue URI::InvalidURIError
          raise Provider::Unreachable, "#{base} is not an absolute URL"
        end

        def fill(provider)
          return unless provider.oidc? && provider.issuer.present?
          return if provider.authorization_url.present? && provider.token_url.present?

          document = read(provider.issuer)

          provider.authorization_url ||= document["authorization_endpoint"]
          provider.token_url ||= document["token_endpoint"]
          provider.userinfo_url ||= document["userinfo_endpoint"]
          provider.jwks_uri ||= document["jwks_uri"]
        end
      end
    end
  end
end
