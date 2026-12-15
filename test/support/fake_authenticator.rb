module Masks
  module Server
    require "webauthn/fake_client"

    module PostQuantumCredentials
      def new_credential(algorithm)
        return [ SecureRandom.random_bytes(16), MlDsa.generate, 0 ] if algorithm == MlDsa::ALGORITHM

        super
      end
    end

    module PostQuantumCoseKeys
      def cose_credential_public_key
        return super unless MlDsa.pkey?(credential[:public_key])

        MlDsa::CoseKey.from_pkey(credential[:public_key]).serialize
      end
    end

    WebAuthn::FakeAuthenticator.prepend(PostQuantumCredentials)
    WebAuthn::FakeAuthenticator::AuthenticatorData.prepend(PostQuantumCoseKeys)

    class FakeAuthenticator
      attr_reader :client, :origin

      def initialize(origin)
        @origin = origin
        @client = WebAuthn::FakeClient.new(origin, encoding: :base64url)
      end

      def register(options, user_verified: true, algorithm: nil)
        client.create(challenge: options["challenge"], user_verified: user_verified, credential_algorithm: algorithm)
      end

      def assert(options, user_verified: true)
        client.get(challenge: options["challenge"], user_verified: user_verified)
      end
    end
  end
end
