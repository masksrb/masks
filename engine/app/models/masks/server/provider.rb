module Masks
  module Server
    class Provider < ApplicationRecord
      class Unreachable < StandardError; end
      class Refused < StandardError; end
      class Untrusted < StandardError; end

      include TenantScoped
      include Archivable

      OIDC = "oidc".freeze
      OAUTH2 = "oauth2".freeze
      SAML = "saml".freeze
      MCP = "mcp".freeze
      PROTOCOLS = [ OIDC, OAUTH2, SAML, MCP ].freeze

      CREDENTIAL = "credential".freeze
      DELEGATE = "delegate".freeze
      ROLES = [ CREDENTIAL, DELEGATE ].freeze

      CLIENT_SECRET_POST = "client_secret_post".freeze
      CLIENT_SECRET_BASIC = "client_secret_basic".freeze
      SIGNED_SECRET = "signed_secret".freeze
      PUBLIC = "none".freeze
      TOKEN_AUTH_METHODS = [ CLIENT_SECRET_POST, CLIENT_SECRET_BASIC, SIGNED_SECRET, PUBLIC ].freeze
      FORM_POST = "form_post".freeze

      OIDC_SUBJECT_CLAIMS = %w[sub oid].freeze
      MAPPED_CLAIMS = (%w[email email_verified] + Actor::PROFILE_CLAIMS.keys).freeze
      CLAIM_PATH = %r{\A[A-Za-z0-9_:@./#-]{1,256}\z}

      encrypts :client_secret
      encrypts :private_key

      has_many :connections, dependent: :destroy
      has_many :groups, dependent: :nullify
      has_many :delegations, through: :connections

      belongs_to :organization, optional: true

      validates :key, presence: true,
                      uniqueness: { scope: :tenant_id },
                      format: { with: /\A[a-z0-9][a-z0-9-]*\z/ }
      validates :name, presence: true
      validates :protocol, inclusion: { in: ->(_) { protocols } }
      validates :role, inclusion: { in: ROLES }
      validates :token_auth_method, inclusion: { in: TOKEN_AUTH_METHODS }
      validates :response_mode, inclusion: { in: [ FORM_POST ] }, allow_nil: true
      validates :client_id, :authorization_url, :token_url, presence: true, unless: :saml?
      validates :idp_entity_id, :idp_sso_url, :idp_certificates, presence: true, if: :saml?
      validates :issuer, presence: true, if: :oidc?
      validates :userinfo_url, presence: true, if: :oauth2?
      validates :resource_url, presence: true, if: :mcp?
      validates :token_auth_method, exclusion: { in: [ PUBLIC ], message: "none is only for an MCP server's own authorization server" }, unless: :mcp?
      validates :subject_claim, format: { with: CLAIM_PATH }
      validates :subject_claim, inclusion: {
        in: OIDC_SUBJECT_CLAIMS,
        message: "must be a claim an issuer never reassigns: #{OIDC_SUBJECT_CLAIMS.join(' or ')}"
      }, if: :oidc?
      validates :team_id, :key_id, :private_key, presence: true, if: :signs_its_secret?
      validate :urls_are_usable
      validate { params_stay_out_of_the_way(:authorize_params) }
      validate :claims_are_mapped
      validate :private_key_is_usable, if: :signs_its_secret?
      validate :certificates_are_usable, if: :saml?
      validate :signup_scopes_stay_ordinary
      validate :delegation_is_possible
      validate :roles_map_to_the_organization
      validate { params_stay_out_of_the_way(:delegation_params) }

      normalizes :issuer, with: ->(value) { value.to_s.strip.chomp("/").presence }
      normalizes :response_mode, with: ->(value) { value.to_s.strip.presence }

      before_validation :name_the_subject, if: :saml?
      before_validation :delegate_always, if: :mcp?

      URLS = %i[authorization_url token_url userinfo_url emails_url jwks_uri issuer idp_sso_url metadata_url
                resource_url registration_url].freeze
      RESERVED_PARAMS = %w[response_type client_id redirect_uri scope state nonce
                           code_challenge code_challenge_method response_mode].freeze

      scope :signing_in, -> { active.where.not(protocol: protocols_like(MCP)) }
      scope :delegating, -> { active.where(delegates: true) }

      class << self
        def families
          { OIDC => Federation::Oidc, OAUTH2 => Federation::OAuth2, SAML => Federation::Saml, MCP => Federation::Mcp }
        end

        def protocols
          PROTOCOLS + (Extensions.protocols.keys - PROTOCOLS)
        end

        def protocols_like(family)
          protocols.select { |key| family_of(key) == family }
        end

        def federation_for(protocol)
          return families.fetch(protocol) if families.key?(protocol)

          held = Extensions.protocols[protocol]

          held ? Extensions.resolve(held.class_name, *families.values) : Federation::Oidc
        end

        def family_of(protocol)
          return protocol if PROTOCOLS.include?(protocol)
          return nil unless Extensions.protocols.key?(protocol)

          families.key(families.values.find { |base| federation_for(protocol) < base })
        end

        def protocol_name(protocol)
          Extensions.protocols[protocol]&.name
        end

        def usable_uri(value)
          uri = URI.parse(value.to_s)

          uri.is_a?(URI::HTTP) && uri.host.present? ? uri : nil
        rescue URI::InvalidURIError
          nil
        end
      end

      def federation
        @federation ||= self.class.federation_for(protocol).new(self)
      end

      def protocol_family
        self.class.family_of(protocol)
      end

      def protocol_name
        self.class.protocol_name(protocol)
      end

      def oidc?
        protocol_family == OIDC
      end

      def oauth2?
        protocol_family == OAUTH2
      end

      def saml?
        protocol_family == SAML
      end

      def mcp?
        protocol_family == MCP
      end

      def delegation_scope
        "#{Scopes::DELEGATE}#{key}"
      end

      def callback_url
        "#{Current.origin}/login/provider/#{key}/callback"
      end

      def delegated_scope_list
        Scopes.list(delegated_scopes)
      end

      def delegating?
        delegates? && !archived?
      end

      def idp_certificate_list
        idp_certificates.to_s.scan(/-----BEGIN CERTIFICATE-----.+?-----END CERTIFICATE-----/m)
      end

      def delegate?
        role == DELEGATE
      end

      def signs_in?
        !archived? && !mcp?
      end

      def signs_its_secret?
        token_auth_method == SIGNED_SECRET
      end

      def form_post?
        response_mode == FORM_POST
      end

      def scope_list
        Scopes.list(scopes)
      end

      def signup_scope_list
        Scopes.list(signup_scopes).presence || Scopes::STANDARD.dup
      end

      def email_domain_list
        email_domains.to_s.downcase.split(/[\s,]+/).reject(&:empty?)
      end

      GROUPS = "groups".freeze

      def offered_to?(organization)
        organization_id.nil? || organization_id == organization&.id
      end

      def group_claim
        role_claim.presence || GROUPS
      end

      def role_from(claims)
        held = Array(claims[GROUPS]).map(&:to_s)

        role_map.each { |group, role| return role if held.include?(group) }

        unmapped_role.presence || Organization::MEMBER
      end

      def welcomes?(email)
        allowed = email_domain_list

        return true if allowed.empty?

        domain = email.to_s.split("@").last.to_s.downcase

        domain.present? && allowed.include?(domain)
      end

      def authoritative_for?(email)
        domain = email.to_s.split("@").last.to_s.downcase

        domain.present? && email_domain_list.include?(domain) && DomainClaim.verified.exists?(domain: domain)
      end

      def vouches_for?(email, verified:)
        return false if email.blank?

        authoritative_for?(email) || (trusts_email && verified)
      end

      def claim_map
        held = claims.is_a?(Hash) ? claims.stringify_keys : {}

        held.merge("sub" => subject_claim)
      end

      def authorize_url(redirect_uri:, state:, scopes: nil, nonce: nil, challenge: nil, prompt: nil, extra: {})
        query = authorize_params.merge(extra).merge(
          "response_type" => "code",
          "client_id" => client_id,
          "redirect_uri" => redirect_uri,
          "scope" => Scopes.join(scopes.presence || scope_list),
          "state" => state
        )

        query["nonce"] = nonce if nonce.present?
        query["prompt"] = prompt if prompt.present?
        query["response_mode"] = response_mode if form_post?

        if challenge.present?
          query["code_challenge"] = challenge
          query["code_challenge_method"] = "S256"
        end

        separator = authorization_url.to_s.include?("?") ? "&" : "?"

        "#{authorization_url}#{separator}#{URI.encode_www_form(query)}"
      end

      private

        def roles_map_to_the_organization
          return if role_map.blank? && unmapped_role.blank?
          return errors.add(:role_map, "needs an organization") if organization.nil?

          unknown = (role_map.values + [ unmapped_role ].compact_blank) - organization.role_list

          errors.add(:role_map, "names roles #{organization.name} does not offer: #{unknown.uniq.join(', ')}") if unknown.any?
        end

        def signup_scopes_stay_ordinary
          reserved = Scopes.reserved(signup_scopes)

          return if reserved.empty?

          errors.add(:signup_scopes, "may not hand out #{Scopes.join(reserved)} to an account it creates")
        end

        def urls_are_usable
          URLS.each do |field|
            value = public_send(field)
            next if value.blank?

            uri = self.class.usable_uri(value)

            next errors.add(field, "must be an absolute http or https URL") if uri.nil?
            next if uri.scheme == "https" || Client.loopback?(uri)

            errors.add(field, "must use https unless it points at a loopback address")
          end
        end

        def params_stay_out_of_the_way(field)
          held = public_send(field)

          return errors.add(field, "must be a set of names and values") unless held.is_a?(Hash)

          taken = held.keys.map(&:to_s) & RESERVED_PARAMS
          errors.add(field, "may not set #{taken.join(', ')} — the request builds those") if taken.any?

          unless held.values.all? { |value| value.is_a?(String) || value.is_a?(Numeric) || [ true, false ].include?(value) }
            errors.add(field, "values have to be plain, not nested")
          end
        end

        def claims_are_mapped
          return errors.add(:claims, "must map claims to where the provider puts them") unless claims.is_a?(Hash)

          unknown = claims.keys.map(&:to_s) - MAPPED_CLAIMS
          errors.add(:claims, "cannot map #{unknown.join(', ')}") if unknown.any?

          unless claims.values.all? { |path| path.is_a?(String) && path.match?(CLAIM_PATH) }
            errors.add(:claims, "paths are names separated by dots")
          end
        end

        def delegate_always
          self.delegates = true
        end

        def delegation_is_possible
          return unless delegates?

          errors.add(:delegates, "is not something a SAML identity provider can do") if saml?
          errors.add(:delegated_scopes, "must name what applications may do with the account") if delegated_scope_list.empty? && !mcp?

          reserved = Scopes.reserved(delegated_scopes)
          errors.add(:delegated_scopes, "may not name #{Scopes.join(reserved)}") if reserved.any?
        end

        def name_the_subject
          self.subject_claim = Federation::Saml::NAME_ID if subject_claim.blank? || (new_record? && subject_claim == "sub")
        end

        def certificates_are_usable
          held = idp_certificate_list

          return errors.add(:idp_certificates, "must hold at least one PEM certificate") if held.empty? && idp_certificates.present?

          held.each { |pem| OpenSSL::X509::Certificate.new(pem) }
        rescue OpenSSL::X509::CertificateError
          errors.add(:idp_certificates, "holds a certificate that could not be read")
        end

        def private_key_is_usable
          return if private_key.blank?

          key = OpenSSL::PKey.read(private_key.to_s)

          errors.add(:private_key, "must be an elliptic curve key") unless key.is_a?(OpenSSL::PKey::EC) && key.private?
        rescue OpenSSL::PKey::PKeyError
          errors.add(:private_key, "is not a PEM private key")
        end
    end
  end
end
