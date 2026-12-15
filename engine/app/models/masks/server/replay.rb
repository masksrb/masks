module Masks
  module Server
    class Replay < ApplicationRecord
      include TenantScoped

      class << self
        def first?(kind, id, expires_in:, within: nil)
          now = Time.current
          return first_on_mysql?(kind.to_s, digest(within, id), now + expires_in, now) if Dialect.mysql?

          claimed = connection.exec_query(sanitize_sql_array([ <<~SQL, Current.tenant.id, kind.to_s, digest(within, id), now + expires_in, now, now ]), "Replay")
            INSERT INTO replays (tenant_id, kind, digest, expires_at, created_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (tenant_id, kind, digest) DO UPDATE
              SET expires_at = EXCLUDED.expires_at, created_at = EXCLUDED.created_at
              WHERE replays.expires_at <= ?
            RETURNING id
          SQL

          claimed.rows.any?
        end

        private

          def first_on_mysql?(kind, digest, expires_at, now)
            held = where(kind: kind, digest: digest)

            return true if held.where(expires_at: ..now).update_all(expires_at: expires_at, created_at: now).positive?

            transaction(requires_new: true) { create!(kind: kind, digest: digest, expires_at: expires_at, created_at: now) }
            true
          rescue ActiveRecord::RecordNotUnique
            false
          end

          def digest(within, id)
            Digest::SHA256.hexdigest([ within&.to_s, id.to_s ].to_json)
          end
      end
    end
  end
end
