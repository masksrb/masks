module Masks
  module Server
    class Signup
      FIELDS = %w[nickname email name phone].freeze
      ASKED = %w[nickname email phone].freeze
      ACTIVE = "active".freeze
      INVITED = "invited".freeze
      PENDING_CONFIRMATION = "pending_confirmation".freeze
      PENDING_APPROVAL = "pending_approval".freeze
      CLAIMED = [ Scopes::OPENID, Scopes::PROFILE, Scopes::EMAIL ].freeze

      class Refused < StandardError
        attr_reader :refusals

        def initialize(refusals)
          @refusals = refusals

          super(refusals.map { |held| held["reason"] }.join(", "))
        end
      end

      attr_reader :client, :policy, :journey, :actor, :transfer, :invitation_url

      def initialize(client:, journey:)
        @client = client
        @journey = journey
        @policy = SignInPolicy.for(client: client)
        @refusals = []
      end

      def create!(fields, password: nil, sign_in: false)
        closed!

        values = normalized(fields)
        @invited = password.nil?

        describe(values)
        credit(password)
        refused!

        Actor.transaction do
          Tenant.where(id: Current.tenant.id).lock.pick(:id)

          @actor = Actor.new(
            values.merge(
              "password" => password,
              "signed_up_at" => Time.current,
              "pending_approval_at" => (Time.current if policy.confirmation == SignInPolicy::APPROVAL),
              "scopes" => Scopes.join(policy.signup_scope_list)
            )
          )

          unless actor.save
            unsaved(actor)
            refused!
          end
        end

        settle
        @transfer = transfer_for(password) if sign_in

        self
      end

      def status
        return PENDING_APPROVAL if actor.pending_approval_at.present?
        return INVITED if @invited
        return PENDING_CONFIRMATION if confirming?

        ACTIVE
      end

      def as_json(*)
        {
          "actor" => actor.claims(CLAIMED, subject: actor.uuid).merge("phone" => actor.phone).compact,
          "status" => status,
          "session_transfer_token" => transfer&.secret,
          "expires_in" => transfer&.expires_in,
          "invitation_url" => invitation_url
        }.compact
      end

      private

        def closed!
          denied!("this sign-in policy does not allow signup") unless policy.signup
          denied!("this sign-in policy signs people in through a provider only") unless policy.local?
          denied!("set up this masks server in the browser first") if Tenant.manage? && !Actor.exists?
        end

        def denied!(description)
          raise Policy::Denied.new("access_denied", description, status: :forbidden)
        end

        def normalized(fields)
          FIELDS.to_h do |field|
            value = ASKED.include?(field) && !policy.asks?(field) ? nil : fields[field]

            [ field, Actor.normalize_value_for(field.to_sym, value) ]
          end
        end

        def describe(values)
          ASKED.each { |field| refuse("missing-#{field}", field) if policy.requires?(field) && values[field].blank? }

          refuse("missing-identifier") if values["nickname"].blank? && values["email"].blank?
          refuse("invalid-phone", "phone") if values["phone"].present? && Senders::Sms.number(values["phone"]).nil?
          refuse("signup-domain-refused", "email") if values["email"].present? && !policy.admits?(values["email"])
        end

        def credit(password)
          return if password.nil?
          return refuse("factor-not-offered", "password") unless policy.first_factor?(:password)

          refusal = Passwords.refusal(password, policy)

          refuse(refusal, "password") if refusal
        end

        def unsaved(actor)
          actor.errors.each do |error|
            field = error.attribute.to_s

            if FIELDS.include?(field)
              refuse("#{reason_for(error.type)}-#{field}", field)
            else
              refuse("invalid-account")
            end
          end
        end

        def reason_for(type)
          case type
          when :taken, :held then "taken"
          when :blank then "missing"
          else "invalid"
          end
        end

        def refuse(reason, field = nil)
          @refusals << { "field" => field, "reason" => reason }.compact
        end

        def refused!
          raise Refused.new(@refusals.uniq) if @refusals.any?
        end

        def settle
          Event.record!(Event::ACCOUNT_CREATED, actor: actor, by: nil, client: client, signup: true, api: true, policy: policy.key)

          if @invited
            @invitation_url = Invitations.open(actor: actor, journey: journey)[:url]
          elsif policy.confirmation != SignInPolicy::CODE
            Verifications.open(actor: actor, journey: journey)
          end

          Confirmations.request_approval(actor, journey: journey) if actor.pending_approval_at.present?
        end

        def transfer_for(password)
          session = Session.start!(
            actor: actor,
            amr: password ? [ "pwd" ] : [],
            policy: policy,
            first_factor: password ? { "factor" => "password" } : {}
          )

          SessionTransfer.from_signup!(session, client: client)
        end

        def confirming?
          actor.email.present? && actor.email_verified_at.nil? &&
            (policy.email_verified || [ SignInPolicy::CODE, SignInPolicy::LINK ].include?(policy.confirmation))
        end
    end
  end
end
