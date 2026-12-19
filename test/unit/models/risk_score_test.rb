module Masks
  module Server
    require "test_helper"

    class RiskScoreTest < ActiveSupport::TestCase
      HOME = "198.51.100.7".freeze
      AWAY = "203.0.113.9".freeze

      setup do
        @actor = create_actor
        @laptop = within { Device.create! }
        @phone = within { Device.create! }
      end

      def signed_in(ip_address: HOME, device: @laptop, at: 1.day.ago)
        within { Session.start!(actor: @actor, device: device, ip_address: ip_address).update_columns(created_at: at) }
      end

      def risk(device: @laptop, ip_address: HOME, breached: false)
        within do
          held = Risk.new(actor: @actor.reload, device: device, ip_address: ip_address, breached: breached)

          [ held.score, held.signals ]
        end
      end

      def refused(times)
        within { times.times { Event.record!(Event::LOGIN_REFUSED, actor: @actor) } }
      end

      test "a device the account has not signed in from in 90 days adds 30" do
        signed_in

        assert_equal [ 0, [] ], risk
        assert_equal [ 30, %w[new_device] ], risk(device: @phone)
        assert_equal [ 30, %w[new_device] ], risk(device: nil)

        signed_in(device: @phone, at: 91.days.ago)

        assert_equal [ 30, %w[new_device] ], risk(device: @phone)
      end

      test "a trusted device does not count as a new one" do
        signed_in
        within { DeviceFactor.remember!(device: @phone, actor: @actor, factor: DeviceFactor::SECOND_FACTOR) }

        assert_equal [ 0, [] ], risk(device: @phone)
      end

      test "a network the account has not signed in from in 90 days adds 25, by /24 and by /48" do
        signed_in
        signed_in(ip_address: "2001:db8:1:1::5")

        assert_equal [ 0, [] ], risk(ip_address: "198.51.100.200")
        assert_equal [ 25, %w[new_network] ], risk(ip_address: "198.51.101.7")
        assert_equal [ 0, [] ], risk(ip_address: "2001:db8:1:ffff::9")
        assert_equal [ 25, %w[new_network] ], risk(ip_address: "2001:db8:2:1::5")

        signed_in(ip_address: AWAY, at: 91.days.ago)

        assert_equal [ 25, %w[new_network] ], risk(ip_address: AWAY)
      end

      test "an account with no sign-in in the last 90 days has no new device or network" do
        signed_in(at: 91.days.ago)

        assert_equal [ 0, [] ], risk(device: @phone, ip_address: AWAY)
      end

      test "a risky network adds 50" do
        within { @tenant.update!(risky_networks: "203.0.113.0/24") }

        assert_equal [ 50, %w[risky_network] ], within { Risk.new(actor: @actor, device: nil, ip_address: AWAY).then { |held| [ held.score, held.signals ] } }
      end

      test "three refused attempts in an hour add 20, and ten add 40 instead" do
        refused(2)
        assert_equal [ 0, [] ], risk

        refused(1)
        assert_equal [ 20, %w[failed_attempts] ], risk

        refused(7)
        assert_equal [ 40, %w[many_failed_attempts] ], risk

        travel(61.minutes) { assert_equal [ 0, [] ], risk }
      end

      test "six months without a sign-in add 10" do
        within { @actor.update_columns(last_login_at: 179.days.ago) }
        assert_equal [ 0, [] ], risk

        within { @actor.update_columns(last_login_at: 181.days.ago) }
        assert_equal [ 10, %w[dormant] ], risk
      end

      test "a breached password adds 40, and the score stops at 100" do
        assert_equal [ 40, %w[breached_password] ], risk(breached: true)

        signed_in
        refused(10)

        assert_equal [ 100, %w[new_device new_network many_failed_attempts breached_password] ], risk(device: @phone, ip_address: AWAY, breached: true)
      end
    end
  end
end
