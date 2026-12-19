module Masks
  module Server
    class ApprovalAssertion
      class Refused < StandardError; end

      TYPE = "masks-approval+jwt".freeze
      ALGORITHM = "ES256".freeze
      CURVE = "P-256".freeze
      LEEWAY = 30
      WINDOW = 60
      MEMORY = WINDOW + (LEEWAY * 2)
      PUBLIC = %w[kty crv x y].freeze

      class << self
        def key_in(assertion)
          public_key!(JWT.decode(assertion.to_s, nil, false).last["jwk"])
        rescue JWT::DecodeError
          raise Refused, "that approval is not a readable JWT"
        end

        def public_key!(jwk)
          raise Refused, "an approval key must be a public P-256 key" unless jwk.is_a?(Hash) && jwk["kty"] == "EC" && jwk["crv"] == CURVE
          raise Refused, "an approval key must be public" if jwk.key?("d")
          raise Refused, "that approval key cannot be read" unless jwk.values_at("x", "y").all?(String)

          jwk.slice(*PUBLIC).tap { |held| JWT::JWK.import(held).verify_key.check_key }
        rescue JWT::JWKError, OpenSSL::PKey::PKeyError, ArgumentError
          raise Refused, "that approval key cannot be read"
        end
      end

      def initialize(assertion, jwk:)
        @assertion = assertion.to_s
        @jwk = jwk
      end

      def check!(issuer:, client:, refresh_token:, scopes:)
        @claims = verified

        raise Refused, "that approval was made by another client" unless claims["iss"] == client.client_id
        raise Refused, "that approval was made for another server" unless claims["aud"] == issuer.url

        timely!

        unless same?(claims["rth"], Proof.digest(refresh_token))
          raise Refused, "that approval was made for another refresh token"
        end

        raise Refused, "that approval names other scopes" unless Scopes.list(claims["scope"].to_s) == Scopes.list(scopes)

        once!
        self
      end

      private

        attr_reader :assertion, :jwk, :claims

        def verified
          payload, header = JWT.decode(
            assertion, JWT::JWK.import(jwk).verify_key, true, algorithms: [ ALGORITHM ], verify_expiration: false
          )

          raise Refused, "an approval must be typed #{TYPE}" unless header["typ"].to_s.casecmp?(TYPE)

          raise Refused, "an approval must carry claims" unless payload.is_a?(Hash)

          payload
        rescue JWT::DecodeError, JWT::JWKError, OpenSSL::PKey::PKeyError
          raise Refused, "that approval was not signed by the key this sign-in holds"
        end

        def timely!
          held = claims["iat"]

          raise Refused, "an approval must say when it was made" unless held.is_a?(Numeric)

          made = Time.at(held).utc

          raise Refused, "that approval was made too long ago" if made < (WINDOW + LEEWAY).seconds.ago
          raise Refused, "that approval was made in the future" if made > LEEWAY.seconds.from_now
        end

        def once!
          raise Refused, "an approval must carry a jti" if claims["jti"].blank?

          unless Replay.first?("approval", claims["jti"], within: Proof.thumbprint(jwk), expires_in: MEMORY)
            raise Refused, "that approval has already been used"
          end
        end

        def same?(given, expected)
          ActiveSupport::SecurityUtils.secure_compare(given.to_s, expected)
        end
    end
  end
end
