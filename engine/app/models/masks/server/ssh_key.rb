module Masks
  module Server
    class SshKey < ApplicationRecord
      include TenantScoped

      class Refused < StandardError
        attr_reader :reason

        def initialize(reason)
          @reason = reason.to_s
          super("the SSH key was refused: #{@reason.tr('_', ' ')}")
        end
      end

      MOST = 20
      NAME_LIMIT = 64

      belongs_to :actor

      validates :name, presence: true, length: { maximum: NAME_LIMIT }

      class << self
        def offered?(tenant = Current.tenant)
          tenant.ldap? && tenant.ldap_posix?
        end

        def add!(actor:, text:, name: nil)
          parsed = SshPublicKey.parse(text)
          label = name.to_s.strip.presence || parsed.comment.presence || parsed.type

          raise Refused, :name if label.length > NAME_LIMIT || label.match?(/[[:cntrl:]]/)

          actor.with_lock do
            held = where(actor_id: actor.id)

            raise Refused, :held if held.exists?(fingerprint: parsed.fingerprint)
            raise Refused, :too_many if held.count >= MOST

            create!(actor: actor, name: label, public_key: parsed.to_s, fingerprint: parsed.fingerprint)
          end
        end
      end
    end
  end
end
