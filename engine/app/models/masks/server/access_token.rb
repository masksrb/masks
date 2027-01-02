module Masks
  module Server
    class AccessToken < Token
      TYPE = "at+jwt".freeze

      def self.lifetime
        1.hour
      end

      def self.decode(secret, issuer:, verify_expiration: true, required: %w[iss exp jti])
        issuer.verify(secret, typ: TYPE, required: required, verify_expiration: verify_expiration)
      end

      def self.issue!(issuer:, actor:, client:, scopes:, audience:, parent: nil, expires_at: nil, act: nil, requested_claims: nil,
                      jkt: nil, authorization_details: nil, organization: nil)
        ceiling = [ expires_at, (client&.access_lifetime || lifetime).from_now ].compact.min

        token = create!(
          actor: actor,
          client: client,
          device: parent&.device,
          session: parent&.session,
          organization: organization || parent&.organization,
          parent: parent,
          scopes: Scopes.join(scopes),
          audience: Array(audience),
          requested_claims: requested_claims,
          authorization_details: authorization_details.presence,
          digest: SecureRandom.uuid,
          jkt: jkt,
          expires_at: ceiling
        )

        token.instance_variable_set(:@jwt, issuer.sign(token.claims(issuer, act: act), typ: TYPE, algorithm: issuer.access_algorithm(client, token.audience)))
        token
      end

      def jti
        digest
      end

      def jwt
        @jwt
      end

      def claims(issuer, act: nil)
        {
          "iss" => issuer.url,
          "sub" => subject(issuer),
          "aud" => audience.one? ? audience.first : audience,
          "exp" => expires_at.to_i,
          "iat" => created_at.to_i,
          "jti" => jti,
          "client_id" => client&.client_id,
          "scope" => Scopes.join(scopes),
          "authorization_details" => authorization_details.presence,
          "act" => act,
          Organization::CLAIM => organization_claim,
          "cnf" => confirmation,
          "tenant" => tenant.to_identity
        }.compact
      end

      def token_type
        bound? ? Proof::SCHEME : "Bearer"
      end
    end
  end
end
