module Masks
  module Server
    class MlDsa
      include JWT::JWA::SigningAlgorithm

      ALGORITHM = "ML-DSA-65".freeze
      OBJECT_ID = "2.16.840.1.101.3.4.3.18".freeze

      class << self
        def generate
          OpenSSL::PKey.generate_key(ALGORITHM)
        end

        def public_key(jwk)
          OpenSSL::PKey.new_raw_public_key(ALGORITHM, Base64.urlsafe_decode64(jwk["pub"].to_s))
        end

        def pkey?(pkey)
          pkey.instance_of?(OpenSSL::PKey::PKey) &&
            OpenSSL::ASN1.decode(pkey.public_to_der).value.first.value.first.oid == OBJECT_ID
        rescue OpenSSL::PKey::PKeyError, OpenSSL::ASN1::ASN1Error, NoMethodError
          false
        end

        def verify_key(jwk)
          return JWT::JWK.new(jwk).verify_key unless jwk["kty"] == "AKP"
          raise ArgumentError, "#{jwk['alg'].presence || 'that'} is not an ML-DSA masks reads" unless jwk["alg"] == ALGORITHM

          public_key(jwk)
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
        return false unless self.class.pkey?(verification_key)

        verification_key.verify(nil, signature, data)
      rescue OpenSSL::PKey::PKeyError
        false
      end

      register_algorithm(new)
    end
  end
end
