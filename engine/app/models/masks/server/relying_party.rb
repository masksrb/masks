module Masks
  module Server
    class RelyingParty
      TIMEOUT = 120_000
      ALGORITHMS = [ MlDsa::ALGORITHM, *%w[ES384 ES512 ES256 PS256 RS256] ].freeze

      def self.for(tenant = Current.tenant, origin = Current.origin)
        new(tenant, origin)
      end

      attr_reader :tenant, :origin

      def initialize(tenant, origin)
        @tenant = tenant
        @origin = origin
      end

      def id
        URI.parse(origin).host
      end

      def party
        @party ||= WebAuthn::RelyingParty.new(
          allowed_origins: [ URI.parse(origin).then { |uri| "#{uri.scheme}://#{uri.authority}" } ],
          name: tenant&.name.presence || id,
          id: id,
          algorithms: ALGORITHMS
        )
      end

      def registration_options(actor, user_verification: "preferred", resident_key: "preferred")
        party.options_for_registration(
          user: {
            id: handle_for(actor),
            name: actor.email.presence || actor.nickname,
            display_name: actor.name.presence || actor.identifier
          },
          exclude: Passkey.where(actor_id: actor.id).pluck(:external_id),
          authenticator_selection: {
            resident_key: resident_key,
            user_verification: user_verification
          }
        )
      end

      def authentication_options(actor = nil)
        party.options_for_authentication(
          allow: actor ? Passkey.where(actor_id: actor.id).pluck(:external_id) : [],
          user_verification: "preferred"
        )
      end

      def verify_registration(response, challenge)
        credential = WebAuthn::Credential.from_create(response, relying_party: party)
        credential.verify(challenge)
        credential
      end

      def verify_authentication(response, challenge, passkey)
        credential = WebAuthn::Credential.from_get(response, relying_party: party)

        credential.verify(
          challenge,
          public_key: passkey.public_key,
          sign_count: passkey.sign_count
        )

        credential
      end

      def handle_for(actor)
        actor.webauthn_id.presence || actor.tap { |held|
          held.update!(webauthn_id: WebAuthn.generate_user_id)
        }.webauthn_id
      end
    end
  end
end
