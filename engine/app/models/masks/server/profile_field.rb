module Masks
  module Server
    class ProfileField < ApplicationRecord
      include TenantScoped

      KEY = /\A[a-z][a-z0-9_]{0,63}\z/
      GROUPS = "groups".freeze
      LONGEST = 1024
      MOST = 50
      MOST_VALUES = 50

      normalizes :key, with: ->(value) { value.to_s.strip.downcase }
      normalizes :name, with: ->(value) { value.to_s.strip }
      normalizes :description, with: ->(value) { value.to_s.strip.presence }

      validates :key, format: { with: KEY, message: "starts with a letter and holds up to 64 lowercase letters, digits, and underscores" },
                      uniqueness: { scope: :tenant_id },
                      exclusion: { in: [ GROUPS ], message: "is taken by the groups an actor is in" }
      validates :name, presence: true, length: { maximum: 100 }
      validates :description, length: { maximum: 300 }
      validate :room_for_another, on: :create
      validate :key_is_kept, on: :update

      before_destroy :forget_everywhere

      scope :listed, -> { order(:name, :key) }
      scope :self_service, -> { where(self_service: true) }

      def read(held)
        values = Array(held).map(&:to_s).compact_blank

        multiple? ? values : values.first
      end

      def clean(given)
        values = (given.is_a?(Array) ? given : [ given ]).map { |value| value.to_s.strip }.compact_blank.uniq

        multiple? ? values : values.first(2).then { |held| held.size > 1 ? held : held.first }
      end

      def problem(held)
        values = Array(held)

        return "holds one value" if !multiple? && values.size > 1
        return "holds at most #{MOST_VALUES} values" if values.size > MOST_VALUES
        return "holds at most #{LONGEST} characters" if values.any? { |value| value.length > LONGEST }
        return "holds a line break or a control character" if values.any? { |value| value.match?(/[[:cntrl:]]/) }

        "holds a comma inside a value" if multiple? && values.any? { |value| value.include?(",") }
      end

      private

        def room_for_another
          errors.add(:base, "a tenant has at most #{MOST} profile fields") if ProfileField.count >= MOST
        end

        def key_is_kept
          errors.add(:key, "cannot change") if key_changed?
        end

        def forget_everywhere
          Actor.select(:id, :tenant_id, :profile_values).find_each do |actor|
            next unless actor.profile_values&.key?(key)

            Actor.where(id: actor.id).update_all(profile_values: actor.profile_values.except(key))
          end

          Client.select(:id, :tenant_id, :released_fields).find_each do |client|
            next unless client.released_fields&.value?(key)

            Client.where(id: client.id).update_all(released_fields: client.released_fields.reject { |_name, source| source == key })
          end
        end
    end
  end
end
