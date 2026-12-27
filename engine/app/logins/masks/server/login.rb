module Masks
  module Server
    class Login
      STATES = [
        LoginStates::HumanCheck,
        LoginStates::Invitation,
        LoginStates::PasswordReset,
        LoginStates::Passkey,
        LoginStates::Provider,
        LoginStates::Identifier,
        LoginStates::Inbox,
        LoginStates::Signup,
        LoginStates::Password,
        LoginStates::EmailCode,
        LoginStates::FirstFactor,
        LoginStates::RiskCheck,
        LoginStates::Suspension,
        LoginStates::AppAccess,
        LoginStates::OrganizationChoice,
        LoginStates::OneTimePassword,
        LoginStates::BackupCode,
        LoginStates::CodeFactor,
        LoginStates::TrustedDevice,
        LoginStates::SecondFactor,
        LoginStates::Protection,
        LoginStates::Confirmation,
        LoginStates::Configure,
        LoginStates::Delegation,
        LoginStates::Consent
      ].freeze

      SETTLED = "settled".freeze
      FIRST_FACTOR_BY = "first_factor_by".freeze
      RELAXED = "relaxed".freeze
      STEP_UP = "step_up".freeze
      REAUTHENTICATE = "reauthenticate".freeze
      ROUTE_POLICY = "route_policy".freeze
      ASKED_FOR = 10.minutes

      def self.states
        Extensions.login_steps.each_value.reduce(STATES) do |held, step|
          state = Extensions.resolve(step.class_name, LoginState)
          raise Extensions::Invalid, "#{step.class_name} is the login step #{state.key}, which masks already has. Rename the class." if held.any? { |one| one.key == state.key }

          beside = step.before || step.after
          at = held.index { |one| one.key == beside } || raise(Extensions::Invalid, "#{step.class_name} goes beside the login step #{beside}, and there is none")

          held.dup.insert(step.after ? at + 1 : at, state)
        end
      end

      def self.permitted_updates
        states.flat_map { |state| state.declared_updates }.uniq
      end

      def self.limit_for(event)
        states.each do |state|
          limit = state.declared_limits[event.to_s]
          return limit if limit
        end

        nil
      end

      attr_reader :store, :updates, :event, :prompt, :warnings, :request, :session, :device, :refusal, :rid
      attr_accessor :redirect_to

      def initialize(store:, request: nil, session: nil, device: nil, rid: nil, event: nil, updates: {}, route_policy: nil)
        @store = store
        @route_policy = route_policy
        @request = request
        @session = session
        @device = device
        @rid = rid
        @event = event.presence&.to_s
        @updates = (updates || {}).stringify_keys
        @warnings = []
        @warning_fields = {}
      end

      def client
        request&.client
      end

      def tenant
        Current.tenant
      end

      def policy
        return SignInPolicy.first_run if first_run?

        @policies ||= {}
        @policies[organization&.id] ||= governing_policy
      end

      def governing_policy
        held = SignInPolicy.for(client: client, tenant: tenant, organization: organization)

        @route_policy ? held.tightened_by(@route_policy) : held
      end

      def organization
        organization_named(state("organization-choice").chosen_key)
      end

      def named_organization
        organization_named(request&.try(:organization_key))
      end

      def first_run?
        return @first_run if defined?(@first_run)

        @first_run = Tenant.manage? && !Actor.exists?
      end

      def first_run!
        remove_instance_variable(:@first_run) if defined?(@first_run)
        remove_instance_variable(:@policies) if defined?(@policies)
      end

      def signing_up
        signed_up = store[LoginStates::Signup::SIGNED_UP]
        first = signed_up ? signed_up["first_run"] : first_run?

        return nil unless signed_up || state("signup").enabled?

        { "firstRun" => first, "steps" => LoginStates::Signup.steps(first, policy) }
      end

      def surface
        prompt == "consent" || (signing_up && !settled?) ? "grant" : "challenge"
      end

      def identifier
        store["identifier"]
      end

      def identifier=(value)
        store["identifier"] = value.to_s.strip.presence
      end

      def actor
        return @actor if defined?(@actor)

        id = store["actor_id"]
        @actor = id ? Actor.find_by(id: id) : session&.actor
      end

      def actor=(record)
        disowned = actor&.id != record&.id

        remove_instance_variable(:@actor) if defined?(@actor)
        store["actor_id"] = record&.id

        disown! if disowned
      end

      def disown!
        store.delete("idled")
        store.delete("factors")
        store.delete("amr")
        store.delete(FIRST_FACTOR_BY)
      end

      def factors
        store["factors"] ||= {}
      end

      def amr
        store["amr"] ||= []
      end

      def noted!(*methods)
        amr.concat(methods.map(&:to_s))
        amr.uniq!
        amr
      end

      def touched?(key)
        until_at = stamp(key, "until")

        until_at.present? && until_at > Time.current
      end

      def factored_at(key)
        stamp(key, "at")
      end

      PRECISION = 6

      def factored!(key, expiry:)
        now = Time.current

        factors[key.to_s] = {
          "at" => now.iso8601(PRECISION),
          "until" => (now + expiry).iso8601(PRECISION)
        }
      end

      def expire!(key)
        store["factors"]&.delete(key.to_s)
      end

      def first_factored_by!(factor, provider: nil, passkey: nil)
        store[FIRST_FACTOR_BY] = {
          "factor" => factor.to_s, "provider_id" => provider&.id, "passkey_id" => passkey&.id
        }.compact
      end

      def first_factored_by
        return store[FIRST_FACTOR_BY] || {} if touched?(:first_factor)
        return session.first_factored_by if signed_in?

        {}
      end

      def organization_unsatisfied?
        governing = organization&.sign_in_policy

        return false if governing.nil? || governing.archived? || actor.nil? || first_run?

        held = first_factored_by
        provider = held["provider_id"] && Provider.signing_in.find_by(id: held["provider_id"])

        return true if provider && !provider.offered_to?(organization)
        return true if held["factor"] == "passkey" && refused_passkey?(governing, held["passkey_id"])

        !governing.admits_first_factor?(held["factor"], provider: provider)
      end

      def refused_passkey?(governing, id)
        return false unless governing.passkey_rules?

        passkey = id && Passkey.find_by(id: id, actor_id: actor.id)

        passkey.nil? || !governing.accepts_passkey?(passkey)
      end

      def organization_refuses?
        governing = organization&.sign_in_policy

        governing.present? && !governing.archived? && actor.present? && !governing.admits?(actor.email)
      end

      def authenticated_at
        factored_at(:first_factor) || (signed_in? ? session.authenticated_at : nil)
      end

      def signed_in?
        session.present? && actor.present? && session.actor_id == actor.id
      end

      def reauthenticating?
        return true if asked_to_reauthenticate?
        return false unless request&.reauthenticate?

        authenticated_at.nil? || authenticated_at < request.created_at
      end

      def reauthenticate!(now = Time.current)
        store[REAUTHENTICATE] = { "until" => (now + ASKED_FOR).to_i, "since" => now.to_f }
      end

      def asked_to_reauthenticate?
        return false unless asked?(REAUTHENTICATE)

        authenticated_at.nil? || authenticated_at < Time.zone.at(store[REAUTHENTICATE]["since"].to_f)
      end

      def stale?
        return true if outlived? || idled?

        age = request&.max_age
        return false if age.nil?

        authenticated_at.nil? || authenticated_at < age.to_i.seconds.ago
      end

      def outlived?
        lifetime = policy.session_lifetime

        lifetime.present? && authenticated_at.present? && authenticated_at < lifetime.seconds.ago
      end

      def idled?
        timeout = policy.session_idle_timeout

        return false if timeout.nil? || !signed_in? || touched?(:first_factor)

        store["idled"] = true if session.idle_for > timeout

        store["idled"] == true
      end

      def first_factored?
        return false if reauthenticating? || stale? || actor.nil? || organization_unsatisfied?

        touched?(:first_factor) || signed_in?
      end

      def stepping_up?
        return false if multi_factored?

        wanted = request.respond_to?(:multi_factor?) && request.multi_factor?

        wanted || (request.present? && policy.apps_require_second_factor) || state("risk-check").stepping_up? ||
          asked?(STEP_UP)
      end

      def relaxed?
        asked?(RELAXED) && !stepping_up? && !policy.second_factor_required
      end

      def skipped_second_factor?
        relaxed? && actor.present? && actor.second_factor? && !touched?(:second_factor) && !amr.include?(Issuer::MULTI_FACTOR)
      end

      def relax!(now = Time.current)
        store[RELAXED] = { "until" => (now + ASKED_FOR).to_i }
      end

      def step_up!(now = Time.current)
        store[STEP_UP] = { "until" => (now + ASKED_FOR).to_i }
      end

      def asked?(key)
        held = store[key]

        held.is_a?(Hash) && held["until"].to_i > Time.current.to_i
      end

      def multi_factored?
        return true if amr.include?(Issuer::MULTI_FACTOR)

        signed_in? && Array(session.amr).include?(Issuer::MULTI_FACTOR)
      end

      def second_factored?
        return false if reauthenticating? || stale? || actor.nil? || stepping_up?

        touched?(:second_factor) || (signed_in? && !session.second_factor_skipped?) || remembered?(:second_factor)
      end

      def second_factor_pending?
        state("second-factor").enabled? && !second_factored?
      end

      def remembered?(factor)
        return false if device.nil? || actor.nil?

        device.remembers?(actor, factor)
      end

      def remember!(factor, expiry: DeviceFactor::LIFETIME)
        Event.record!(Event::DEVICE_TRUSTED, actor: actor, device: device, factor: factor.to_s)

        DeviceFactor.remember!(device: device, actor: actor, factor: factor, expiry: expiry)
      end

      def warn!(*keys, field: nil)
        @as_json = nil

        keys.compact.map(&:to_s).each do |key|
          warnings << key unless warnings.include?(key)
          @warning_fields[key] = field.to_s if field
        end
      end

      def carried
        warnings.map { |key| [ key, @warning_fields[key] ] }
      end

      def carry!(held)
        Array(held).each { |key, field| warn!(key, field: field) }
      end

      def settled?
        prompt == SETTLED
      end

      def prompted?
        prompt.present? && !settled?
      end

      def refused?
        refusal.present?
      end

      def update
        @as_json = nil
        forget_vanished_actor!
        states.each(&:reload!)
        Current.organization = organization
        catch(LoginState::HALT) { states.each { |state| state.event!(event) } } if event
        Current.organization = organization
        @prompting = nil

        states.each do |state|
          @prompting = state
          state.factor!
        end

        @prompting = nil
        @prompt = SETTLED
        self
      rescue LoginState::PromptRequired => denial
        @prompt = denial.prompt
        self
      rescue LoginState::Refused => denial
        @refusal = denial
        self
      ensure
        states.each(&:cleanup!)
      end

      def start_over!
        @as_json = nil
        states.each(&:start_over!)
        store.replace({})
        self
      end

      def state(key)
        states_by_key.fetch(key.to_s)
      end

      def messages
        warnings.filter_map do |key|
          notice = I18n.t("logins.notices.#{key}", default: nil)
          text = notice || I18n.t("logins.warnings.#{key}", default: nil)

          next unless text

          { "key" => key, "text" => text, "tone" => notice ? "note" : "note note-bad", "field" => @warning_fields[key] }.compact
        end
      end

      def message_for(field)
        messages.find { |message| message["field"] == field.to_s }
      end

      def copy
        key = prompt.to_s.tr("-", "_")
        shared = I18n.t("logins.shared", default: {})
        shared = shared.merge(I18n.t("logins.signing_up", default: {})) if signing_up
        named = key.present? ? I18n.t("logins.#{key}", default: {}) : {}

        shared.merge(named.is_a?(Hash) ? named : {}).transform_keys(&:to_s)
      end

      def as_json(*)
        @as_json ||= build_json
      end

      def client_json
        return nil if client.nil?

        {
          "name" => client.name,
          "id" => client.client_id,
          "logo" => client.logo_url(actor),
          "site" => client.link(:client_uri),
          "terms" => client.link(:tos_uri),
          "privacy" => client.link(:policy_uri),
          "returnsTo" => SectorIdentifier.host(request.redirect_uri)
        }.compact
      end

      private

        def hint
          request.try(:login_hint) if identifier.blank?
        end

        def organization_named(key)
          return nil if key.blank?

          @organizations ||= {}
          @organizations.fetch(key) { @organizations[key] = Organization.active.find_by(key: key) }
        end

        def build_json
          base = {
            "prompt" => prompt,
            "settled" => settled?,
            "copy" => copy,
            "warnings" => warnings,
            "messages" => messages,
            "identifier" => identifier,
            "hint" => hint,
            "rid" => rid,
            "docs" => ::Rails.configuration.masks.docs_url,
            "actor" => actor && { "nickname" => actor.nickname, "name" => actor.name,
                                  "identifier" => actor.identifier, "card" => card_json },
            "client" => client_json,
            "tenant" => tenant && {
              "name" => tenant.name, "logo" => tenant.logo_url
            }.compact,
            "signingUp" => signing_up,
            "surface" => surface
          }

          answering.reduce(base) { |json, state| state.enabled? ? json.merge(state.as_json) : json }
        end

        def card_json
          actor.card_json if authenticated_at
        end

        def forget_vanished_actor!
          return if store["actor_id"].blank? || actor.present?

          store.replace({})
          remove_instance_variable(:@actor) if defined?(@actor)
        end

        def stamp(key, field)
          value = store["factors"]&.dig(key.to_s, field)
          return nil if value.blank?

          Time.iso8601(value)
        rescue ArgumentError
          nil
        end

        def states
          states_by_key.values
        end

        def answering
          return states if @prompting.nil?

          states.take(states.index(@prompting) + 1)
        end

        def states_by_key
          @states_by_key ||= self.class.states.index_by(&:key).transform_values { |cls| cls.new(self) }
        end
    end
  end
end
