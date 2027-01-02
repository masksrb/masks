module Masks
  module Server
    class Client
      module ReleasedFields
        extend ActiveSupport::Concern

        MOST = 50
        CLAIM = %r{\A[A-Za-z0-9][\w:./-]{0,127}\z}
        HEADER = /\A[A-Za-z][A-Za-z0-9-]{0,63}\z/
        TAKEN_CLAIMS = (Actor::PROFILE_CLAIMS.keys + [
          Actor::GROUPS_CLAIM, Actor::ORGANIZATIONS_CLAIM, Actor::INVITATIONS_CLAIM, Actor::IDENTITIES_CLAIM,
          Organization::CLAIM
        ] + %w[
          iss sub aud exp nbf iat jti auth_time nonce acr amr azp at_hash c_hash s_hash sid sub_jwk cnf act may_act
          scope client_id events toe txn email email_verified phone_number phone_number_verified address updated_at
          tenant typ status active username token_type authorization_details htm htu ath
        ]).uniq.freeze
        MASKS_CLAIM = /\Amasks:/i
        TAKEN_HEADERS = %w[
          remote-user remote-email remote-name remote-groups remote-addr remote-host remote-port
          authorization authentication-info cookie cookie2 set-cookie set-cookie2 host origin referer referrer-policy
          connection keep-alive te trailer transfer-encoding upgrade expect via forwarded max-forwards
          accept accept-charset accept-encoding accept-language accept-ranges range if-range if-match if-none-match
          if-modified-since if-unmodified-since age allow alt-svc cache-control clear-site-data date etag expires
          last-modified link location pragma refresh retry-after server server-timing strict-transport-security
          user-agent vary warning www-authenticate client-ip true-client-ip cf-connecting-ip dpop early-data
          x-real-ip x-client-ip x-cluster-client-ip x-request-id x-request-start x-runtime x-csrf-token x-requested-with
          x-http-method-override x-http-method x-method-override x-rewrite-url x-accel-redirect x-sendfile
          x-frame-options x-content-type-options x-xss-protection x-permitted-cross-domain-policies x-download-options
        ].freeze
        TAKEN_HEADER_FAMILIES = /\A(?:x-forwarded|x-original|x-accel|x-envoy|x-masks|masks|proxy|sec|content|access-control|cross-origin)(?:-|\z)/

        included do
          normalizes :released_fields, with: lambda { |value|
            next value unless value.is_a?(Hash)

            value.to_h { |name, source| [ name.to_s.strip, source.to_s.strip ] }.reject { |name, source| name.empty? && source.empty? }
          }

          validate :released_fields_are_usable, if: -> { will_save_change_to_released_fields? || (will_save_change_to_protocol? && released_fields.present?) }
        end

        private

          def released_fields_are_usable
            held = released_fields

            return errors.add(:released_fields, "map each name to a profile field or groups") unless held.is_a?(Hash)
            return errors.add(:released_fields, "hold at most #{MOST} names") if held.size > MOST

            known = ProfileField.where(key: held.values).pluck(:key) + [ ProfileField::GROUPS ]
            repeated = held.keys.group_by(&:downcase).values.select(&:many?).map(&:first)

            held.each do |name, source|
              errors.add(:base, "#{source.presence || 'an empty field'} is not a profile field here") unless known.include?(source)

              refusal = released_name_refusal(name)
              errors.add(:base, "#{name.presence || 'an empty name'} #{refusal}") if refusal
            end

            repeated.each { |name| errors.add(:base, "#{name} is named twice") } if forward?
          end

          def released_name_refusal(name)
            return header_refusal(name) if forward?
            return "is not a SAML attribute name" if saml? && !name.match?(%r{\A[\w:./-]{1,256}\z})
            return ("is already one of the SAML attributes" if (saml_attributes || {}).key?(name)) if saml?
            return "is not a claim name" unless name.match?(CLAIM)

            "is a claim masks or a standard already uses" if TAKEN_CLAIMS.include?(name) || name.match?(MASKS_CLAIM)
          end

          def header_refusal(name)
            return "is not a header name" unless name.match?(HEADER)

            held = name.downcase
            "is a header masks, the proxy, or the browser already uses" if TAKEN_HEADERS.include?(held) || held.match?(TAKEN_HEADER_FAMILIES)
          end
      end
    end
  end
end
