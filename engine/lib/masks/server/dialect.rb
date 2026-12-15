module Masks
  module Server
    module Dialect
      LIKE = "LIKE ? ESCAPE '\\'".freeze
      MYSQL_LIKE = "LIKE ?".freeze
      MYSQL_ELEMENT = "TEXT CHARACTER SET utf8mb4 COLLATE utf8mb4_bin".freeze

      class << self
        def of(connection)
          if SQLite.sqlite?(connection) then :sqlite
          elsif MySQL.mysql?(connection) then :mysql
          else :postgres
          end
        end

        def database
          adapter = ApplicationRecord.connection_db_config.adapter.to_s

          if adapter.start_with?("sqlite") then :sqlite
          elsif adapter.start_with?("mysql") || adapter == "trilogy" then :mysql
          else :postgres
          end
        end

        def sqlite?
          database == :sqlite
        end

        def mysql?
          database == :mysql
        end

        def like
          mysql? ? MYSQL_LIKE : LIKE
        end

        def ended_at(on = database)
          case on
          when :sqlite then "MIN(COALESCE(consumed_at, expires_at), COALESCE(expires_at, consumed_at))"
          when :mysql then "CAST(LEAST(COALESCE(consumed_at, expires_at), COALESCE(expires_at, consumed_at)) AS DATETIME(6))"
          else "LEAST(consumed_at, expires_at)"
          end
        end

        def elements(column, array: false)
          case database
          when :sqlite
            "json_each(CASE json_type(#{column}) WHEN 'array' THEN #{column} ELSE '[]' END)"
          when :mysql
            "JSON_TABLE(CASE JSON_TYPE(#{column}) WHEN 'ARRAY' THEN #{column} ELSE JSON_ARRAY() END, " \
              "'$[*]' COLUMNS (value #{MYSQL_ELEMENT} PATH '$')) AS elements"
          else
            return "unnest(#{column}) AS value" if array

            "jsonb_array_elements_text(CASE jsonb_typeof(#{column}) WHEN 'array' THEN #{column} ELSE '[]' END) AS value"
          end
        end

        def includes(column, array: false)
          any(column, "value = ?", array: array)
        end

        def includes_like(column, array: false)
          any(column, "value #{like}", array: array)
        end

        def matches(*columns)
          columns.map { |column| "lower(#{column}) #{like.sub('?', 'lower(:term)')}" }.join(" OR ")
        end

        def ended(comparison)
          raise ArgumentError, "#{comparison} is not a comparison" unless %w[< >=].include?(comparison)

          "#{ended_at} #{comparison} ?"
        end

        def idle_within(column, seconds)
          "#{seconds} IS NULL OR #{column} IS NULL OR #{seconds_after(column, seconds)}"
        end

        def seconds_after(column, seconds)
          case database
          when :sqlite then "unixepoch(#{column}, 'subsec') + #{seconds} > unixepoch(?, 'subsec')"
          when :mysql then "#{column} + INTERVAL #{seconds} SECOND > ?"
          else "#{column} + make_interval(secs => #{seconds}) > ?"
          end
        end

        def flag(column, key)
          case database
          when :sqlite then "json_extract(#{column}, '$.#{key}') IN (1, 'true')"
          when :mysql then "#{field(column, key)} = 'true'"
          else "#{column}->>'#{key}' = 'true'"
          end
        end

        def text_type
          mysql? ? "CHAR" : "text"
        end

        def field(column, key)
          raise ArgumentError, "#{key} is not a JSON key masks reads" unless key.to_s.match?(/\A\w+\z/)

          mysql? ? "JSON_VALUE(#{column}, '$.#{key}') COLLATE #{MySQL::COLLATION}" : "#{column}->>'#{key}'"
        end

        def field_is(column, key)
          "#{field(column, key)} = ?"
        end

        def fields_missing(column, *keys)
          keys.map { |key| "#{field(column, key)} IS NULL" }.join(" AND ")
        end

        def overlaps(column, key)
          length = sqlite? ? "length" : "char_length"

          "(substr(#{column}, 1, #{length}(:#{key})) = :#{key} OR substr(:#{key}, 1, #{length}(#{column})) = #{column})"
        end

        def contains?(held, wanted)
          case wanted
          when Hash then held.is_a?(Hash) && wanted.all? { |key, value| held.key?(key) && contains?(held[key], value) }
          when Array then held.is_a?(Array) && wanted.all? { |value| held.any? { |item| contains?(item, value) } }
          else held == wanted
          end
        end

        def holds_scope?(scopes, held, standard)
          return false if scopes.nil?

          entries = scopes.split(/[\s,]+/).reject(&:empty?)

          return true if entries.any? { |entry| entry == held || (entry.end_with?(":") && held.start_with?(entry) && held.length > entry.length) }

          scopes.delete(" ").empty? && JSON.parse(standard).include?(held)
        end

        private

          def any(column, condition, array:)
            return "(SELECT COUNT(*) FROM #{elements(column)} WHERE #{condition}) > 0" if mysql?

            "EXISTS (SELECT 1 FROM #{elements(column, array: array)} WHERE #{condition})"
          end
      end
    end
  end
end
