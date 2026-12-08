module Masks
  module Client
    class MlDsa
      include JWT::JWA::SigningAlgorithm

      ALGORITHM = "ML-DSA-65".freeze
      SEEDED = [ "3034020100300b060960864801650304031204228020" ].pack("H*").freeze

      class << self
        def available?
          return @available unless @available.nil?

          @available = begin
            OpenSSL::PKey.generate_key(ALGORITHM)
            true
          rescue OpenSSL::PKey::PKeyError, ArgumentError, NoMethodError
            false
          end
        end

        def public_key(jwk)
          OpenSSL::PKey.new_raw_public_key(ALGORITHM, Base64.urlsafe_decode64(jwk["pub"].to_s))
        end

        def private_key(seed)
          OpenSSL::PKey.read(SEEDED + seed.b)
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
