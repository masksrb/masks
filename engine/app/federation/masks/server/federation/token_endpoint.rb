module Masks
  module Server
    module Federation
      class TokenEndpoint
        SIGNED_SECRET_LIFETIME = 5.minutes

        attr_reader :provider, :http

        def initialize(provider, http)
          @provider = provider
          @http = http
        end

        def redeem!(code:, redirect_uri:, verifier: nil)
          post(
            grant_type: "authorization_code",
            code: code,
            redirect_uri: redirect_uri,
            code_verifier: verifier,
            resource: provider.resource_url.presence
          )
        end

        def refresh!(refresh_token)
          post(
            grant_type: "refresh_token",
            refresh_token: refresh_token,
            resource: provider.resource_url.presence
          )
        end

        private

          def post(**params)
            named = { client_id: provider.client_id }

            case provider.token_auth_method
            when Provider::CLIENT_SECRET_BASIC
              http.post_form(provider.token_url, params, basic: [ provider.client_id, provider.client_secret ])
            when Provider::SIGNED_SECRET
              http.post_form(provider.token_url, params.merge(named, client_secret: signed_secret))
            when Provider::PUBLIC
              http.post_form(provider.token_url, params.merge(named))
            else
              http.post_form(provider.token_url, params.merge(named, client_secret: provider.client_secret))
            end
          end

          def signed_secret
            now = Time.current.to_i
            key = OpenSSL::PKey.read(provider.private_key.to_s)

            JWT.encode(
              { "iss" => provider.team_id, "iat" => now, "exp" => now + SIGNED_SECRET_LIFETIME.to_i,
                "aud" => provider.issuer, "sub" => provider.client_id },
              key, "ES256", kid: provider.key_id
            )
          end
      end
    end
  end
end
