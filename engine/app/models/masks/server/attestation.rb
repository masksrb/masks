module Masks
  module Server
    class Attestation
      REQUESTED = "direct".freeze

      class Roots
        def find(aaguid:, **)
          Authenticator.describing(aaguid)&.attestation_certificates
        end
      end

      class << self
        def wanted?
          SignInPolicy.active.any?(&:attests_passkeys?)
        end

        def verified?(response)
          WebAuthn::AttestationStatement::ATTESTATION_TYPES_WITH_ROOT.include?(response.attestation_type) &&
            Authenticator.describing(response.aaguid)&.attestable? || false
        end
      end
    end
  end
end
