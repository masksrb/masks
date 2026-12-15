module Masks
  module Server
    class Replay < ApplicationRecord
      include TenantScoped

      MYSQL_UPSERT = <<~SQL.squish.freeze
        INSERT INTO replays (tenant_id, kind, digest, expires_at, created_at) VALUES (?, ?, ?, ?, ?) AS fresh
        ON DUPLICATE KEY UPDATE
          id = IF(replays.expires_at <= ?, LAST_INSERT_ID(replays.id), LAST_INSERT_ID(0) + replays.id),
          created_at = IF(replays.expires_at <= ?, fresh.created_at, replays.created_at),
          expires_at = IF(replays.expires_at <= ?, fresh.expires_at, replays.expires_at)
      SQL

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
            connection.exec_update(sanitize_sql_array([ MYSQL_UPSERT, Current.tenant.id, kind, digest, expires_at, now, now, now, now ]), "Replay")

            connection.uncached { connection.select_value("SELECT LAST_INSERT_ID()") }.to_i.positive?
          end

          def digest(within, id)
            Digest::SHA256.hexdigest([ within&.to_s, id.to_s ].to_json)
          end
      end
    end
  end
end
