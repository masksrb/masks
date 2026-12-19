module Masks
  module Server
    module LoginStates
      class Protection < LoginState
        HELD = "protection".freeze
        OFFERED = "protection_offered".freeze
        WINDOW = 15.minutes

        accepts :code, :passkey, :kept, :factor

        handles "protect:otp", limit: :verifying do
          add_otp
        end

        handles "protect:passkey-challenge" do
          offer_passkey
        end

        handles "protect:passkey", limit: :verifying do
          add_passkey
        end

        handles "protect:code-send", limit: :sending do
          send_code
        end

        handles "protect:code", limit: :verifying do
          add_code
        end

        handles "protect:done" do
          finish
        end

        prompts "protect" do
          open! if required? || offered_at_signup?
          open?
        end

        def enabled?
          actor.present? && login.first_factored? && (required? || open? || offered_at_signup?)
        end

        def as_json
          {
            "protection" => {
              "required" => required?,
              "offers" => offers,
              "otp" => otp_json,
              "passkeys" => {
                "count" => actor.passkeys.count,
                "verified" => actor.verified_passkeys?,
                "accepted" => login.policy.passkey_model_names.presence,
                "options" => @passkey_options
              }.compact,
              "backupCodes" => {
                "issued" => held["codes"],
                "remaining" => actor.backup_codes_remaining
              }.compact,
              "codes" => codes_json
            }
          }
        end

        def start_over!
          login.store.delete(HELD)
          login.store.delete(OFFERED)
        end

        def cleanup!
          stored = login.store[HELD]

          login.store.delete(HELD) if stored.present? && stored["expires_at"].to_i <= Time.current.to_i
        end

        def required?
          return false unless login.first_factored? && !actor.second_factor?

          actor.manages? || ((login.policy.second_factor_required || login.stepping_up?) && held_codes.empty?)
        end

        def offers
          @offers ||= begin
            offered = actor.manages? ? SignInPolicy::SECOND_FACTORS : login.policy.second_factors

            { "otp" => offered.include?("otp"), "passkey" => offered.include?("passkey"),
              "backupCodes" => offered.include?("backup_codes") }.merge(
                CodeFactors::FACTORS.to_h { |factor| [ factor, offered.include?(factor) && code_offerable?(factor) ] }
              )
          end
        end

        def reload!
          @offers = nil
        end

        private

          def held
            stored = login.store[HELD]

            stored.present? && stored["actor_id"] == actor.id ? stored : {}
          end

          def open?
            held.present?
          end

          def offered_at_signup?
            login.store[Signup::SIGNED_UP].present? && login.store[OFFERED].blank? && !actor.second_factor? &&
              held_codes.empty? && offers.except("backupCodes").values.any?
          end

          def open!
            return if open?

            login.store[OFFERED] = true

            login.store[HELD] = { "actor_id" => actor.id, "expires_at" => (Time.current + WINDOW).to_i }
          end

          def hold(**values)
            login.store[HELD] = held.merge(values.stringify_keys)
          end

          def otp_json
            return { "enabled" => true } if actor.otp?

            secret = otp_secret
            uri = AuthenticatorApp.uri(secret, actor: actor, tenant: tenant)

            {
              "enabled" => false,
              "secret" => AuthenticatorApp.grouped(secret),
              "uri" => uri,
              "qr" => AuthenticatorApp.qr(uri)
            }
          end

          def otp_secret
            held["otp_secret"] || (open? && hold(otp_secret: ROTP::Base32.random)["otp_secret"]) ||
              ROTP::Base32.random
          end

          def add_otp
            return unless open? && !actor.otp? && offers["otp"]

            unless actor.adopt_otp!(otp_secret, update(:code))
              refused! "protect_otp"
              return warn!("invalid-code")
            end

            Event.record!(Event::AUTHENTICATOR_ENABLED, actor: actor)

            hold(otp_secret: nil)
            factor_added! "otp", "mfa"
          end

          def offer_passkey
            return unless open? && offers["passkey"]

            options = relying_party.registration_options(actor, user_verification: "required")

            @passkey_options = options.as_json
            hold(passkey: { "challenge" => options.challenge })
          end

          def add_passkey
            return unless open? && offers["passkey"]

            challenge = held.dig("passkey", "challenge")
            hold(passkey: nil)

            return warn!("passkey-expired") if challenge.blank?
            return warn!("passkey-crowded") if Masks::Server::Passkey.crowded?(actor)

            enrollment = relying_party.verify_registration(JSON.parse(update(:passkey).to_s), challenge)

            unless enrollment.user_verified?
              refused! "protect_passkey"
              return warn!("passkey-unverified")
            end

            Masks::Server::Passkey.register!(actor: actor, enrollment: enrollment, policy: login.policy)

            factor_added! "swk", "user", "mfa"
          rescue Masks::Server::Passkey::Refused => refusal
            refused! "protect_passkey", reason: refusal.reason.tr("-", "_")
            warn! refusal.reason
          rescue WebAuthn::Error, COSE::Error, JSON::ParserError, ActiveRecord::RecordInvalid
            refused! "protect_passkey"
            warn! "passkey-unusable"
          end

          def held_codes
            CodeFactors::FACTORS.select { |factor| CodeFactors.held?(actor, factor) }
          end

          def code_offerable?(factor)
            CodeFactors.address(actor, factor).present? && CodeFactors.deliverable?(factor)
          end

          def codes_json
            CodeFactors::FACTORS.select { |factor| offers[factor] }.to_h do |factor|
              [ factor, { "enabled" => CodeFactors.held?(actor, factor),
                          "to" => CodeFactors.address(actor, factor),
                          "sent" => held.dig("code", "factor") == factor || nil }.compact ]
            end
          end

          def send_code
            factor = update(:factor).to_s
            return unless open? && offers[factor] && !CodeFactors.held?(actor, factor)

            sent = CodeFactors.send!(actor, factor, journey: Masks::Server::Journey.sign_in(login))

            hold(code: { "factor" => factor, "token_id" => sent.id })
          end

          def add_code
            factor = held.dig("code", "factor")
            return unless open? && offers[factor]

            token = CodeFactors.sent(actor, factor, held.dig("code", "token_id"))
            return warn!("confirmation-expired") if token.nil?

            unless token.verify(update(:code))
              refused! "protect_#{factor}_code"
              return warn!("invalid-code")
            end

            hold(code: nil)
            CodeFactors.enable!(actor, factor)

            factor_added! CodeFactors.amr(factor), "mfa"
          end

          def issue_backup_codes
            return unless offers["backupCodes"] && !actor.backup_codes?

            codes = actor.generate_backup_codes!

            Event.record!(Event::BACKUP_CODES_GENERATED, actor: actor, count: codes.length)

            hold(codes: codes)
          end

          def factor_added!(*methods)
            issue_backup_codes

            second_factored!(*methods)
          end

          def finish
            return unless open?
            return warn!("second-factor-required") if required?
            return warn!("backup-codes-unkept") if held["codes"].present? && !kept?

            login.store.delete(HELD)
          end

          def kept?
            ActiveModel::Type::Boolean.new.cast(update(:kept))
          end

          def relying_party
            RelyingParty.for(tenant, Current.origin)
          end
      end
    end
  end
end
