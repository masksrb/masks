module Masks
  module Server
    class PosixId < ApplicationRecord
      include TenantScoped

      UID = "uid".freeze
      GID = "gid".freeze

      belongs_to :actor, optional: true
      belongs_to :group, optional: true

      validates :kind, inclusion: { in: [ UID, GID ] }

      class << self
        def free
          start = (where(allocated: true).maximum(:number) || (Posix::FIRST - 1)) + 1
          taken = where(number: start..).distinct.pluck(:number).to_set

          Enumerator.new do |numbers|
            (start..Posix::HIGHEST).each { |number| numbers << number unless taken.include?(number) || Posix::KEPT_BACK.cover?(number) }
          end
        end

        def claim!(kind, number, actor: nil, group: nil)
          held = find_or_create_by!(kind: kind, number: number) do |claimed|
            claimed.actor = actor
            claimed.group = group
          end

          return held if refusal(kind, number, actor: actor, group: group).nil?

          raise ActiveRecord::RecordNotUnique, "#{kind} #{number} was claimed at the same time"
        end

        def refusal(kind, number, actor: nil, group: nil)
          return "is from #{Posix::LOWEST} to #{Posix::HIGHEST}, outside #{Posix::KEPT_BACK.min} to #{Posix::KEPT_BACK.max}" unless fits?(number)

          held = find_by(kind: kind, number: number)

          return nil if held.nil?
          return nil if actor && held.actor_id == actor.id && actor.persisted?
          return nil if group && held.group_id == group.id && group.persisted?
          return nil if actor && kind == GID && held.group_id

          held.actor_id || held.group_id ? "belongs to another account or group" : "was used before, and an id is never used again"
        end

        def fits?(number)
          number.between?(Posix::LOWEST, Posix::HIGHEST) && !Posix::KEPT_BACK.cover?(number)
        end
      end
    end
  end
end
