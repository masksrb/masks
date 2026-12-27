module Masks
  module Server
    class SignInPolicy < ApplicationRecord
      include TenantScoped
      include Archivable
      include PasskeyRules

      SIGNUP_FIELDS = %w[nickname email name phone].freeze
      ASKED_FIELDS = %w[nickname email phone].freeze
      OFF = "off".freeze
      OPTIONAL = "optional".freeze
      REQUIRED = "required".freeze
      PRESENCE = [ OFF, OPTIONAL, REQUIRED ].freeze

      FIRST_FACTORS = %w[password passkey provider email_code].freeze
      IDENTIFYING = %w[password passkey email_code].freeze
      SECOND_FACTORS = %w[otp passkey backup_codes email sms trusted_device].freeze

      NONE = "none".freeze
      CODE = "code".freeze
      LINK = "link".freeze
      APPROVAL = "approval".freeze
      CONFIRMATIONS = [ NONE, CODE, LINK, APPROVAL ].freeze

      SIGNUP = "signup".freeze
      ALWAYS = "always".freeze
      CAPTCHAS = [ OFF, SIGNUP, ALWAYS ].freeze

      SESSION = "session".freeze
      TOKEN = "token".freeze
      CREDENTIALS = [ SESSION, TOKEN ].freeze

      SHORTEST_SESSION = 5.minutes
      LONGEST_SESSION = 400.days

      has_many :clients, dependent: :nullify
      has_many :organizations, dependent: :nullify

      validates :key, presence: true,
                      uniqueness: { scope: :tenant_id },
                      format: { with: /\A[a-z0-9][a-z0-9-]*\z/ }
      validates :name, presence: true
      validates :nickname, :email, :phone, inclusion: { in: PRESENCE }
      validates :confirmation, inclusion: { in: CONFIRMATIONS }
      validates :captcha, inclusion: { in: CAPTCHAS }
      validates :password_minimum, numericality: { only_integer: true, in: Actor::MINIMUM_PASSWORD..256 }
      validates :session_lifetime, :session_idle_timeout,
                numericality: { only_integer: true, in: SHORTEST_SESSION.to_i..LONGEST_SESSION.to_i },
                allow_nil: true
      validate :idle_fits_the_lifetime
      validates :proof_of_work, numericality: { only_integer: true, in: 0..ProofOfWork::HARDEST }
      validates :risk_step_up_at, :risk_refuse_at, numericality: { only_integer: true, in: 1..Risk::MOST }, allow_nil: true
      validate :refusing_is_stricter
      validate :factors_are_known
      validate :something_names_an_account
      validate :confirmation_has_somewhere_to_go
      validate :hiding_needs_a_code
      validate :signup_scopes_stay_ordinary
      validate :a_default_keeps_a_local_way_in
      validate :a_required_password_is_offered
      validate :accepts_a_known_credential

      normalizes :accepts, with: ->(held) { Array(held).map { |one| one.to_s.strip.downcase }.reject(&:empty?).uniq }

      normalizes :email_domains, with: ->(held) {
        Array(held).map { |one| one.to_s.strip.downcase.delete_prefix("@") }.reject(&:empty?).uniq
      }

      class << self
        def default
          new(key: "default", name: "Default")
        end

        def first_run
          new(key: "first-run", name: "First run", signup: true, nickname: REQUIRED, email: REQUIRED, phone: OFF,
              proof_of_work: 0)
        end

        def for(client: nil, tenant: Current.tenant, organization: nil)
          [ organization&.sign_in_policy, client&.sign_in_policy, tenant&.sign_in_policy ]
            .compact.find { |policy| !policy.archived? } || default
        end
      end

      def accepts?(credential)
        accepts.include?(credential.to_s)
      end

      def session_shortfall(session, now = Time.current)
        return :first_factor unless first_factor?(session.first_factor)
        return :age if session_lifetime && session.authenticated_at < now - session_lifetime.seconds
        return :idle if session_idle_timeout && session.idle_for(now) > session_idle_timeout
        return :second_factor if second_factor_required && !Array(session.amr).include?(Issuer::MULTI_FACTOR)

        nil
      end

      def tightened_by(other)
        shared = first_factors & other.first_factors

        dup.tap do |held|
          held.first_factors = shared.presence || other.first_factors
          held.second_factor_required ||= other.second_factor_required
          held.session_lifetime = [ session_lifetime, other.session_lifetime ].compact.min
          held.session_idle_timeout = [ session_idle_timeout, other.session_idle_timeout ].compact.min
        end
      end

      def bounds_sessions?
        session_lifetime.present? || session_idle_timeout.present?
      end

      def asks?(field)
        public_send(field) != OFF
      end

      def requires?(field)
        public_send(field) == REQUIRED
      end

      def signup_refusals(values)
        refusals = ASKED_FIELDS.filter_map { |field| [ "missing-#{field}", field ] if requires?(field) && values[field].blank? }

        refusals << [ "missing-identifier", nil ] if values["nickname"].blank? && values["email"].blank?
        refusals << [ "invalid-phone", "phone" ] if values["phone"].present? && Senders::Sms.number(values["phone"]).nil?
        refusals << [ "signup-domain-refused", "email" ] if values["email"].present? && !admits?(values["email"])
        refusals
      end

      def password_refusal(password, breaches: true)
        return "factor-not-offered" unless first_factor?(:password)

        Passwords.refusal(password, self, breaches: breaches)
      end

      def confirms_email?(actor)
        actor.email_unconfirmed? &&
          (email_verified || (actor.signed_up_at.present? && [ CODE, LINK ].include?(confirmation)))
      end

      def first_factor?(factor)
        first_factors.include?(factor.to_s)
      end

      def admits_first_factor?(factor, provider: nil)
        return false unless first_factor?(factor)

        factor.to_s != "provider" || (provider.present? && offers?(provider))
      end

      def identifies?
        IDENTIFYING.any? { |factor| first_factor?(factor) }
      end

      def local?
        first_factor?(:password) || first_factor?(:passkey)
      end

      def second_factor?(factor)
        second_factors.include?(factor.to_s)
      end

      def admits?(email)
        return true if email_domains.empty?

        domain = email.to_s.split("@").last.to_s.downcase

        email_domains.include?(domain)
      end

      def offers?(provider)
        providers.nil? || providers.include?(provider.key)
      end

      def passkey_signup?
        first_factor?(:passkey) && !password_required
      end

      def proves_work?
        signup && proof_of_work.to_i.positive?
      end

      def captcha_on?(event)
        case captcha
        when ALWAYS then true
        when SIGNUP then event.to_s == SIGNUP
        else false
        end
      end

      def signup_scope_list
        signup_scopes.present? ? Scopes.list(signup_scopes) : Scopes::STANDARD
      end

      private

        def factors_are_known
          errors.add(:first_factors, "must include at least one way to sign in") if first_factors.blank?

          unknown = Array(first_factors) - FIRST_FACTORS
          errors.add(:first_factors, "does not know #{unknown.join(', ')}") if unknown.any?

          unknown = Array(second_factors) - SECOND_FACTORS
          errors.add(:second_factors, "does not know #{unknown.join(', ')}") if unknown.any?

          if (second_factor_required || apps_require_second_factor) &&
             (Array(second_factors) - %w[backup_codes trusted_device]).empty?
            errors.add(:second_factors, "must offer more than backup codes when one is required")
          end
        end

        def refusing_is_stricter
          return unless risk_step_up_at && risk_refuse_at

          errors.add(:risk_refuse_at, "must be higher than the score that asks for a second factor") if risk_refuse_at <= risk_step_up_at
        end

        def idle_fits_the_lifetime
          return unless session_lifetime && session_idle_timeout

          errors.add(:session_idle_timeout, "must be shorter than the session lifetime") if session_idle_timeout >= session_lifetime
        end

        def something_names_an_account
          if nickname == OFF && email == OFF
            errors.add(:base, "An account needs a nickname or an email")
          end

          case tenant&.named_by
          when Tenant::NICKNAME
            errors.add(:nickname, "is required, because this tenant names accounts by nickname") unless requires?(:nickname)
          when Tenant::EMAIL
            errors.add(:email, "is required, because this tenant names accounts by email") unless requires?(:email)
          end
        end

        def confirmation_has_somewhere_to_go
          return unless [ CODE, LINK ].include?(confirmation)

          errors.add(:confirmation, "by email needs the email to be required") unless requires?(:email)
        end

        def hiding_needs_a_code
          return unless hidden

          errors.add(:hidden, "needs the email to be required") unless requires?(:email)
        end

        def a_default_keeps_a_local_way_in
          return if local? || !persisted?
          return unless Tenant.exists?(sign_in_policy_id: id)

          errors.add(:first_factors, "must keep a password or a passkey while this is the tenant's default, so managers are never locked out")
        end

        def a_required_password_is_offered
          return unless password_required && !first_factor?(:password)

          errors.add(:password_required, "needs passwords among the ways to sign in")
        end

        def accepts_a_known_credential
          errors.add(:accepts, "must include a session or a token") if accepts.blank?

          unknown = Array(accepts) - CREDENTIALS
          errors.add(:accepts, "does not know #{unknown.join(', ')}") if unknown.any?
        end

        def signup_scopes_stay_ordinary
          reserved = Scopes.reserved(signup_scopes)

          errors.add(:signup_scopes, "may not include #{Scopes.join(reserved)}") if reserved.any?
        end
    end
  end
end
