module Masks
  module Server
    class MlDsa
      include JWT::JWA::SigningAlgorithm

      ALGORITHM = "ML-DSA-65".freeze

      class << self
        def generate
          OpenSSL::PKey.generate_key(ALGORITHM)
        end

        def public_key(jwk)
          OpenSSL::PKey.new_raw_public_key(ALGORITHM, Base64.urlsafe_decode64(jwk["pub"].to_s))
        end

        def jwk(pkey)
          { "kty" => "AKP", "pub" => Base64.urlsafe_encode64(pkey.raw_public_key, padding: false) }
        end
      end

      def initialize
        @alg = ALGORITHM
      end

      def sign(data:, signing_key:)
        signing_key.sign(nil, data)
      end

      def verify(data:, signature:, verification_key:)
        verification_key.verify(nil, signature, data)
      rescue OpenSSL::PKey::PKeyError
        false
      end

      register_algorithm(new)
    end
  end
end
