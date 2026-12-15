module Masks
  module Server
    class MlDsa
      COSE_ALGORITHM = -49
      COSE_KEY_TYPE = 7
      COSE_PUBLIC = -1

      class CoseKey < COSE::Key::Base
        attr_reader :pub

        def self.enforce_type(map)
          raise COSE::MalformedKeyError, "Not an AKP key" unless map[LABEL_KTY] == COSE_KEY_TYPE
          raise COSE::UnknownKeyType, "#{map[LABEL_ALG].inspect} is not an ML-DSA masks reads" unless map[LABEL_ALG] == COSE_ALGORITHM
        end

        def self.keyword_arguments_for_initialize(map)
          { pub: map[COSE_PUBLIC] }
        end

        def self.from_pkey(pkey)
          new(alg: COSE_ALGORITHM, pub: pkey.raw_public_key)
        end

        def initialize(pub:, **attributes)
          super(**attributes)
          @pub = pub
        end

        def map
          super.merge(LABEL_KTY => COSE_KEY_TYPE, COSE_PUBLIC => pub)
        end

        def to_pkey
          raise COSE::Error, "#{alg.inspect} is not an ML-DSA masks reads" unless alg == COSE_ALGORITHM

          OpenSSL::PKey.new_raw_public_key(ALGORITHM, pub.to_s)
        rescue OpenSSL::PKey::PKeyError => e
          raise COSE::Error, e.message
        end
      end

      class CoseAlgorithm < COSE::Algorithm::SignatureAlgorithm
        private

          def valid_key?(key)
            case key
            when CoseKey then key.alg.nil? || key.alg == id
            when OpenSSL::PKey::PKey then MlDsa.pkey?(key)
            else false
            end
          end

          def to_pkey(key)
            case key
            when CoseKey then key.to_pkey
            when OpenSSL::PKey::PKey then key
            else raise COSE::Error, "Incompatible key for algorithm"
            end
          end

          def valid_signature?(key, signature, verification_data)
            to_pkey(key).verify(nil, signature, verification_data)
          rescue OpenSSL::PKey::PKeyError
            false
          end
      end

      module CoseKeys
        def deserialize(data)
          map = cbor_decode(data)

          map.is_a?(Hash) && map[COSE::Key::Base::LABEL_KTY] == COSE_KEY_TYPE ? CoseKey.from_map(map) : super
        end

        def from_pkey(pkey)
          MlDsa.pkey?(pkey) ? CoseKey.from_pkey(pkey) : super
        end
      end

      COSE::Key.singleton_class.prepend(CoseKeys)
      COSE::Algorithm.register(CoseAlgorithm.new(COSE_ALGORITHM, ALGORITHM))
    end
  end
end
