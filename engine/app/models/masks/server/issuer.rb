module Masks
  module Server
    class Issuer
      ACR_PASSWORD = "urn:masks:acr:pwd".freeze
      ACR_MULTI_FACTOR = "urn:masks:acr:mfa".freeze
      MULTI_FACTOR = "mfa".freeze
      ACR_VALUES = [ ACR_PASSWORD, ACR_MULTI_FACTOR ].freeze
      LOGOUT_EVENT = "http://schemas.openid.net/event/backchannel-logout".freeze
      LOGOUT_TOKEN_LIFETIME = 2.minutes
      LOGOUT_TOKEN_TYPE = "logout+jwt".freeze

      attr_reader :tenant, :origin

      def initialize(tenant, origin)
        @tenant = tenant
        @origin = origin.to_s.chomp("/")
      end

      def url
        origin
      end

      def key(algorithm = tenant.signing_algorithm)
        (@keys ||= {})[algorithm] ||= tenant.signing_key(algorithm)
      end

      def manage_resource
        "#{url}/manage"
      end

      def protected_resource
        {
          "resource" => manage_resource,
          "authorization_servers" => [ url ],
          "scopes_supported" => ManageRoles::SCOPES,
          "bearer_methods_supported" => [ "header" ],
          "tenant" => tenant.to_identity
        }.merge(manage_descriptions)
      end

      def manage_descriptions
        default = { "scope_descriptions" => described_manage(I18n.default_locale) }

        Locales.available.reduce(default) do |held, locale|
          held.merge("scope_descriptions##{Locales.tag(locale)}" => described_manage(locale))
        end
      end

      def described_manage(locale)
        ManageRoles::SCOPES.index_with { |scope| Scopes.description_for(scope, locale: locale) }
      end

      def sign(claims, typ: "JWT", algorithm: nil)
        key(algorithm || tenant.signing_algorithm).sign(claims, typ: typ)
      end

      def access_algorithm(client, audience)
        client&.access_token_signed_response_alg.presence ||
          (SigningKey::POST_QUANTUM if Array(audience) == [ manage_resource ]) ||
          tenant.signing_algorithm
      end

      def verify(token, typ:, required:, verify_expiration: true)
        claims, header = JWT.decode(
          token.to_s, nil, true,
          algorithms: SigningKey::ALGORITHMS,
          iss: url, verify_iss: true,
          verify_expiration: verify_expiration,
          required_claims: required
        ) { |held| verification_key(held) }

        held = header["typ"].to_s.downcase.delete_prefix("application/")

        raise JWT::DecodeError, "that token is typed #{header['typ'].inspect}, not #{typ}" unless held == typ

        claims
      end

      def jwks
        @jwks ||= { "keys" => Tenancy.switch(tenant) { SigningKey.published.map(&:public_jwk) } }
      end

      def verification_key(header)
        jwk = jwks["keys"].find { |key| key["kid"] == header["kid"] && key["alg"] == header["alg"] }

        raise JWT::DecodeError, "no published key fits that token" if jwk.nil?

        MlDsa.verify_key(jwk)
      end

      def half_hash(value, algorithm = SigningKey::RSA)
        return nil if value.blank? || !SigningKey::DIGESTS.key?(algorithm)

        digest = SigningKey::DIGESTS.fetch(algorithm).digest(value.to_s)

        Base64.urlsafe_encode64(digest[0, digest.bytesize / 2], padding: false)
      end

      def subject_for(actor, client)
        return nil if actor.nil?

        held = [ actor.id, client&.id ]

        (@subjects ||= {}).fetch(held) { @subjects[held] = Subjects.for(actor, client) }
      end

      def id_token(actor:, client:, nonce: nil, issued_at: Time.current,
                   authenticated_at: nil, access_token: nil, code: nil, amr: nil, sid: nil, organization: nil,
                   groups: nil)
        subject = subject_for(actor, client)

        sign(actor.released_to(client).compact.merge({
          "iss" => url,
          "sub" => subject,
          "aud" => client.client_id,
          "exp" => 15.minutes.from_now.to_i,
          "iat" => issued_at.to_i,
          "auth_time" => (authenticated_at || issued_at).to_i,
          "acr" => acr_for(amr),
          "amr" => Array(amr).presence,
          "nonce" => nonce,
          "sid" => sid,
          Organization::CLAIM => organization&.claim_for(actor),
          Actor::GROUPS_CLAIM => groups,
          "at_hash" => half_hash(access_token, client.id_token_algorithm),
          "c_hash" => half_hash(code, client.id_token_algorithm),
          "tenant" => tenant.to_identity,
          Actor::AVATARS_CLAIM => Avatars.urls(actor, subject: subject, origin: url)
        }.compact), algorithm: client.id_token_algorithm)
      end

      def logout_token(client:, subject:, sid: nil, issued_at: Time.current)
        sign({
          "iss" => url,
          "aud" => client.client_id,
          "iat" => issued_at.to_i,
          "exp" => (issued_at + LOGOUT_TOKEN_LIFETIME).to_i,
          "jti" => SecureRandom.uuid,
          "events" => { LOGOUT_EVENT => {} },
          "sub" => subject,
          "sid" => sid
        }.compact, typ: LOGOUT_TOKEN_TYPE, algorithm: client.id_token_algorithm)
      end

      def acr_for(amr)
        Array(amr).include?(MULTI_FACTOR) ? ACR_MULTI_FACTOR : ACR_PASSWORD
      end

      def signals_configuration
        {
          "spec_version" => "1_0",
          "issuer" => url,
          "jwks_uri" => "#{url}/.well-known/jwks.json",
          "delivery_methods_supported" => [ SignalStream::PUSH ],
          "configuration_endpoint" => "#{url}/ssf/streams",
          "status_endpoint" => "#{url}/ssf/status",
          "verification_endpoint" => "#{url}/ssf/verify",
          "authorization_schemes" => [ { "spec_urn" => "urn:ietf:rfc:6749" } ],
          "default_subjects" => "ALL"
        }
      end

      def discovery
        {
          "issuer" => url,
          "tenant" => tenant.to_identity,
          "authorization_endpoint" => "#{url}/authorize",
          "token_endpoint" => "#{url}/token",
          "userinfo_endpoint" => "#{url}/userinfo",
          "avatar_endpoint" => "#{url}/avatars",
          "avatar_styles_supported" => Avatars::STYLES,
          "avatar_sizes_supported" => Avatars::SIZES,
          "jwks_uri" => "#{url}/.well-known/jwks.json",
          "registration_endpoint" => (("#{url}/register") if tenant.registers?),
          "client_id_metadata_document_supported" => tenant.registers?,
          "pushed_authorization_request_endpoint" => "#{url}/par",
          "device_authorization_endpoint" => "#{url}/device_authorization",
          "handshake_endpoint" => "#{url}/handshake",
          "enrollment_endpoint" => "#{url}/enrollments",
          "masks_protocol_version" => Masks::PROTOCOL_VERSION,
          "revocation_endpoint" => "#{url}/revoke",
          "session_transfer_endpoint" => "#{url}/session_transfer",
          "approval_key_endpoint" => "#{url}/approval_keys",
          "signup_endpoint" => "#{url}/signup",
          "organization_endpoint" => "#{url}/organizations",
          "introspection_endpoint" => "#{url}/introspect",
          "end_session_endpoint" => "#{url}/logout",
          "frontchannel_logout_supported" => false,
          "backchannel_logout_supported" => true,
          "backchannel_logout_session_supported" => true,
          "scopes_supported" => Scopes::DESCRIBED.keys,
          "ui_locales_supported" => Locales.available.map { |locale| Locales.tag(locale) },
          "response_types_supported" => Client::RESPONSE_TYPES,
          "response_modes_supported" => [ "query" ],
          "grant_types_supported" => Client::GRANT_TYPES,
          "revocation_endpoint_auth_methods_supported" => Client::AUTH_METHODS,
          "introspection_endpoint_auth_methods_supported" => Client::AUTH_METHODS,
          "subject_types_supported" => Subjects::TYPES,
          "acr_values_supported" => ACR_VALUES,
          "id_token_signing_alg_values_supported" => SigningKey::ALGORITHMS,
          "token_endpoint_auth_methods_supported" => Client::AUTH_METHODS,
          "token_endpoint_auth_signing_alg_values_supported" => ClientKeys::ALGORITHMS,
          "revocation_endpoint_auth_signing_alg_values_supported" => ClientKeys::ALGORITHMS,
          "introspection_endpoint_auth_signing_alg_values_supported" => ClientKeys::ALGORITHMS,
          "code_challenge_methods_supported" => Client::CHALLENGE_METHODS,
          "dpop_signing_alg_values_supported" => Proof::ALGORITHMS,
          "claims_supported" => %w[
            iss sub aud exp iat auth_time nonce sid
            preferred_username name picture email email_verified tenant act identities org orgs
            org_invitations groups
          ] + [ Actor::AVATARS_CLAIM ],
          "authorization_response_iss_parameter_supported" => true,
          "resource_indicators_supported" => true,
          "require_pushed_authorization_requests" => false,
          "request_parameter_supported" => true,
          "request_object_signing_alg_values_supported" => ClientKeys::ALGORITHMS,
          "request_uri_parameter_supported" => false,
          "claims_parameter_supported" => true,
          "authorization_details_types_supported" => AuthorizationDetails.supported_types
        }.compact
      end
    end
  end
end
