module Masks
  module Server
    require "test_helper"

    class CleanupJobTest < ActiveSupport::TestCase
      setup do
        @actor = create_actor
        @client = create_client
      end

      def chain(refreshes:)
        within do
          session = Session.start!(actor: @actor)
          code = AuthorizationCode.mint!(actor: @actor, client: @client, session: session, scopes: "openid")
          code.consume!
          held = RefreshToken.mint!(actor: @actor, client: @client, parent: code, scopes: "openid")

          refreshes.times do
            held.consume!
            held = RefreshToken.mint!(actor: @actor, client: @client, parent: held, scopes: "openid")
          end

          [ code, held ]
        end
      end

      test "a tenant claimed by its first visitor and never set up is dropped after the grace period" do
        squatted = Tenant.create!(subdomain: "squat-#{SecureRandom.hex(3)}", name: "squat", created_at: 8.days.ago)
        fresh = Tenant.create!(subdomain: "fresh-#{SecureRandom.hex(3)}", name: "fresh")

        CleanupJob.perform_now

        assert_not Tenant.exists?(squatted.id)
        assert Tenant.exists?(fresh.id)
        assert Tenant.exists?(@tenant.id), "a tenant with an account is set up"
      end

      test "a code whose refresh token is still live is kept, and the job finishes" do
        code, live = chain(refreshes: 2)

        travel 8.days do
          within { live.update!(expires_at: 30.days.from_now) }

          CleanupJob.perform_now

          assert within { Token.exists?(code.id) }
          assert within { RefreshToken.redeem(live.secret) }
        end
      end

      test "a chain with nothing live left is deleted whole" do
        code, last = chain(refreshes: 3)

        travel RefreshToken.lifetime + CleanupJob::GRACE + 1.day do
          CleanupJob.perform_now

          refute within { Token.families(code.id).exists? }
          refute within { Token.exists?(last.id) }
        end
      end

      test "a spent refresh token stays recognizable while its chain is live" do
        _, live = chain(refreshes: 1)
        spent = within { live.parent }

        travel 20.days do
          CleanupJob.perform_now

          assert within { Token.exists?(spent.id) }
          assert_equal 1, within { spent.revoke_family! }
          refute within { RefreshToken.redeem(live.secret) }
        end
      end

      test "a session that ended stays while a live token names it" do
        _, live = chain(refreshes: 0)
        session = within { live.session }

        within { session.update!(expires_at: 1.minute.from_now) }

        travel 8.days do
          within { live.update!(expires_at: 30.days.from_now) }

          CleanupJob.perform_now

          assert within { Session.exists?(session.id) }
        end
      end

      test "a tenant with tens of thousands of ended rows is swept in bounded time, and metrics still count" do
        now = Time.current

        within do
          Session.insert_all(Array.new(20_000) do
            { tenant_id: @tenant.id, actor_id: @actor.id, digest: SecureRandom.hex(32), authenticated_at: now - 40.days,
              expires_at: now - 30.days, created_at: now - 40.days, updated_at: now - 40.days }
          end)
          Token.insert_all(Array.new(20_000) do
            { tenant_id: @tenant.id, kind: AccessToken.sti_name, actor_id: @actor.id, client_id: @client.id,
              digest: SecureRandom.hex(32), expires_at: now - 30.days, created_at: now - 31.days, updated_at: now - 31.days }
          end)
          Token.insert_all(Array.new(1_000) do
            { tenant_id: @tenant.id, kind: AccessToken.sti_name, actor_id: @actor.id, client_id: @client.id,
              digest: SecureRandom.hex(32), expires_at: now + 1.hour, created_at: now - 1.minute, updated_at: now - 1.minute }
          end)
        end

        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        CleanupJob.perform_now
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

        assert_operator elapsed, :<, 60
        assert_equal 1_000, within { Token.count }
        assert_equal 0, within { Session.count }

        scraped = Metrics.new.to_s

        assert_includes scraped, %(masks_access_tokens_last_hour{tenant="#{@tenant.subdomain}"} 1000)
        assert_includes scraped, %(masks_sessions_live{tenant="#{@tenant.subdomain}"} 0)
      end

      test "one tenant failing does not stop the others" do
        other = other_tenant
        stale = within(other) { Session.start!(actor: create_actor(other)).tap { |held| held.update!(expires_at: 1.minute.from_now) } }

        failing = CleanupJob.new
        failing.define_singleton_method(:sweep) do |tenant|
          raise "broken" if tenant.id != other.id

          super(tenant)
        end

        travel 8.days do
          assert_raises(CleanupJob::Incomplete) { failing.perform_now }

          refute within(other) { Session.exists?(stale.id) }
        end
      end
    end
  end
end
