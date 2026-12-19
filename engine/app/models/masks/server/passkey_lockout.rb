module Masks
  module Server
    class PasskeyLockout
      Standing = Data.define(:passkeys, :connected)

      class << self
        def console
          Client.active.find_by(client_id: Client::CONSOLE_ID)
        end

        def governs_managers?(policy)
          chosen = console&.sign_in_policy

          return chosen.id == policy.id if chosen && (chosen.id == policy.id || !chosen.archived?)

          Current.tenant.sign_in_policy_id == policy.id
        end

        def shuts_managers_out?(client: console, tenant: Current.tenant)
          new(SignInPolicy.for(client: client, tenant: tenant)).every_manager?
        end

        def refusal
          "These passkey rules would lock out every manager. Sign in as a manager and add a passkey they accept first."
        end
      end

      attr_reader :policy

      def initialize(policy, organization: nil, everyone: false)
        @policy = policy
        @everyone = everyone
        @organization = organization
      end

      def refused
        counts[:refused]
      end

      def locked_out
        counts[:locked_out]
      end

      def managers_locked_out
        @managers_locked_out ||= managers.count { |actor, standing| shut_out?(actor, standing) }
      end

      def every_manager?
        return false unless policy.passkey_rules?

        entering = managers.select { |actor, standing| enters?(actor, standing, standing.passkeys) }

        entering.any? && entering.all? { |actor, standing| shut_out?(actor, standing) }
      end

      private

        def counts
          @counts ||= { refused: 0, locked_out: 0 }.tap do |found|
            next unless policy.passkey_rules?

            people.where(id: Passkey.select(:actor_id)).in_batches(of: 500) do |batch|
              standings(batch).each do |actor, standing|
                found[:refused] += 1 unless standing.passkeys.all? { |passkey| policy.accepts_passkey?(passkey) }
                found[:locked_out] += 1 if shut_out?(actor, standing)
              end
            end
          end
        end

        def people
          scope = Actor.where(suspended_at: nil)
          organizations = @organization ? [ @organization.id ] : covered_organizations

          return scope if organizations.nil?

          scope.where(id: Membership.accepted.where(organization_id: organizations).select(:actor_id))
        end

        def covered_organizations
          return nil if @everyone || !policy.persisted?
          return nil if Current.tenant.sign_in_policy_id == policy.id || policy.clients.active.exists?

          policy.organizations.active.ids.presence
        end

        def managers
          @managers ||= standings(Actor.where(suspended_at: nil).merge(Actor.holding(Scopes::MANAGE)))
        end

        def standings(actors)
          held = actors.to_a
          passkeys = Passkey.where(actor_id: held.map(&:id)).includes(:authenticator).group_by(&:actor_id)
          connections = Connection.live.where(actor_id: held.map(&:id), provider: offered_providers).distinct.pluck(:actor_id).to_set

          held.map do |actor|
            [ actor, Standing.new(passkeys: passkeys.fetch(actor.id, []), connected: connections.include?(actor.id)) ]
          end
        end

        def offered_providers
          @offered_providers ||= Provider.signing_in.select { |provider| policy.offers?(provider) }
        end

        def shut_out?(actor, standing)
          enters?(actor, standing, standing.passkeys) &&
            !enters?(actor, standing, standing.passkeys.select { |passkey| policy.accepts_passkey?(passkey) })
        end

        def enters?(actor, standing, usable)
          verified = usable.any?(&:user_verified?)

          return true if verified && policy.first_factor?(:passkey)

          others = other_first_factors(actor, standing)
          others << :passkey if usable.any? && policy.first_factor?(:passkey)

          others.any? { |factor| confirms?(actor, standing, factor, verified) }
        end

        def other_first_factors(actor, standing)
          [].tap do |ways|
            ways << :password if policy.first_factor?(:password) && actor.password?
            ways << :provider if policy.first_factor?(:provider) && standing.connected
            ways << :email_code if policy.first_factor?(:email_code) && actor.email_verified_at.present? && ActorMailer.deliverable?
          end
        end

        def confirms?(actor, standing, first, verified)
          codes = CodeFactors::FACTORS.select { |factor| CodeFactors.held?(actor, factor) }

          return true unless actor.otp? || codes.any? || standing.passkeys.any?(&:user_verified?)
          return true if verified || actor.otp? || actor.backup_codes?

          codes.any? do |factor|
            CodeFactors.deliverable?(factor) && (factor != "email" || %i[password passkey].include?(first))
          end
        end
    end
  end
end
