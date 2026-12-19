module Masks
  module Server
    class NotificationJob < ApplicationJob
      queue_as :mailers

      def perform(event_id, origin: nil)
        event = Event.includes(:actor, :client, :device, :by, :by_client).find_by(id: event_id)

        return if event.nil?

        Current.origin ||= origin

        Notifications.deliver(event)
      end
    end
  end
end
