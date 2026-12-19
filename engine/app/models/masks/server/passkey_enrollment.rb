module Masks
  module Server
    class PasskeyEnrollment
      attr_reader :credential

      delegate :id, :public_key, :sign_count, :response, to: :credential

      def initialize(credential, attested:)
        @credential = credential
        @attested = attested
      end

      def attested?
        @attested
      end

      def user_verified?
        !!response&.authenticator_data&.user_verified?
      end

      def aaguid
        response&.attestation_object&.authenticator_data&.attested_credential_data&.aaguid
      rescue StandardError
        nil
      end
    end
  end
end
