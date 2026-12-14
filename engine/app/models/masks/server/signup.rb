module Masks
  module Server
    class Signup
      FIELDS = SignInPolicy::SIGNUP_FIELDS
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

        policy.signup_refusals(values).each { |reason, field| refuse(reason, field) }
        refuse(policy.password_refusal(password, breaches: @refusals.empty?), "password") if password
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
        @transfer = transfer_for if sign_in

        self
      end

      def status
        return PENDING_APPROVAL if actor.pending_approval_at.present?
        return INVITED unless actor.password?
        return PENDING_CONFIRMATION if policy.confirms_email?(actor)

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
          denied!("this sign-in policy offers signup only to a proven email address") if policy.hidden
          denied!("set up this masks server in the browser first") if Tenant.manage? && !Actor.exists?
        end

        def denied!(description)
          raise Policy::Denied.new("access_denied", description, status: :forbidden)
        end

        def normalized(fields)
          FIELDS.to_h do |field|
            value = SignInPolicy::ASKED_FIELDS.include?(field) && !policy.asks?(field) ? nil : fields[field]

            [ field, Actor.normalize_value_for(field.to_sym, value) ]
          end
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
          return if reason.nil?

          @refusals << { "field" => field, "reason" => reason }.compact
        end

        def refused!
          raise Refused.new(@refusals.uniq) if @refusals.any?
        end

        def settle
          Event.record!(Event::ACCOUNT_CREATED, actor: actor, by: nil, client: client, signup: true, api: true, policy: policy.key)

          if actor.password?
            Verifications.open(actor: actor, journey: journey) unless policy.confirmation == SignInPolicy::CODE
          else
            @invitation_url = Invitations.open(actor: actor, journey: journey)[:url]
          end

          Confirmations.request_approval(actor, journey: journey) if actor.pending_approval_at.present?
        end

        def transfer_for
          SessionTransfer.from_signup!(
            actor: actor, client: client, policy: policy,
            amr: actor.password? ? [ "pwd" ] : [],
            first_factor: actor.password? ? { "factor" => "password" } : {}
          )
        end
    end
  end
end
