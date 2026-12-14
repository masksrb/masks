module Masks
  module Server
    require "test_helper"

    class EventNotificationTest < ActiveSupport::TestCase
      setup do
        @actor = create_actor(@tenant, email: "owner@example.com")
        @subscribers = []
      end

      teardown { @subscribers.each { |subscriber| ActiveSupport::Notifications.unsubscribe(subscriber) } }

      def on(action = nil, &block)
        @subscribers << Masks.on(action, &block)
      end

      def record(action = Event::ACTOR_UPDATED, **details)
        within { Event.record!(action, actor: @actor, ip_address: "203.0.113.9", user_agent: "curl", **details) }
      end

      test "an event is a notification named after its action, with the exported event as payload" do
        payloads = []
        @subscribers << ActiveSupport::Notifications.subscribe("actor.updated.masks") { |event| payloads << event.payload }

        held = record(field: "name")

        assert_equal 1, payloads.size
        assert_equal "actor.updated", payloads.first[:action]
        assert_equal @tenant.subdomain, payloads.first[:tenant]
        assert_equal @actor.uuid, payloads.first[:actor]
        assert_equal({ "field" => "name" }, payloads.first[:details])
        assert_equal held, payloads.first[:record]
      end

      test "Masks.on hands a block the event record, for one action or for every action" do
        updated = []
        every = []
        on("actor.updated") { |event| updated << event.action }
        on { |event| every << event.action }

        record
        record(Event::PASSWORD_CHANGED)

        assert_equal [ "actor.updated" ], updated
        assert_equal [ "actor.updated", "password.changed" ], every
      end

      test "nothing is exported while no one listens" do
        queries = []
        callback = ->(_name, _start, _finish, _id, payload) { queries << payload[:sql] if payload[:sql].include?('"clients"') }

        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { record }

        assert_empty queries
      end

      test "the event log writes one line with the action, the tenant, and the actor, and no address" do
        lines = []
        logger = ActiveSupport::Logger.new(StringIO.new)
        logger.define_singleton_method(:info) { |line| lines << line }

        held = ::Rails.logger
        ::Rails.logger = logger
        with_masks_config(log_events: true) { record }
        with_masks_config(log_events: false) { record }
        ::Rails.logger = held

        assert_equal [ "masks: actor.updated tenant=#{@tenant.subdomain} actor=#{@actor.uuid}" ], lines
      end
    end
  end
end
