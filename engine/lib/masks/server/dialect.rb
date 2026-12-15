module Masks
  module Server
    module Dialect
      LIKE = "LIKE ? ESCAPE '\\'".freeze

      class << self
        def sqlite?
          ApplicationRecord.connection_db_config.adapter.to_s.start_with?("sqlite")
        end

        def ended_at(sqlite = sqlite?)
          if sqlite
            "MIN(COALESCE(consumed_at, expires_at), COALESCE(expires_at, consumed_at))"
          else
            "LEAST(consumed_at, expires_at)"
          end
        end

        def elements(column, array: false)
          return "json_each(CASE json_type(#{column}) WHEN 'array' THEN #{column} ELSE '[]' END)" if sqlite?

          return "unnest(#{column}) AS value" if array

          "jsonb_array_elements_text(CASE jsonb_typeof(#{column}) WHEN 'array' THEN #{column} ELSE '[]' END) AS value"
        end

        def includes(column, array: false)
          "EXISTS (SELECT 1 FROM #{elements(column, array: array)} WHERE value = ?)"
        end

        def includes_like(column, array: false)
          "EXISTS (SELECT 1 FROM #{elements(column, array: array)} WHERE value #{LIKE})"
        end

        def matches(*columns)
          columns.map { |column| "lower(#{column}) #{LIKE.sub('?', 'lower(:term)')}" }.join(" OR ")
        end

        def ended(comparison)
          raise ArgumentError, "#{comparison} is not a comparison" unless %w[< >=].include?(comparison)

          "#{ended_at} #{comparison} ?"
        end

        def idle_within(column, seconds)
          "#{seconds} IS NULL OR #{column} IS NULL OR #{seconds_after(column, seconds)}"
        end

        def seconds_after(column, seconds)
          if sqlite?
            "unixepoch(#{column}, 'subsec') + #{seconds} > unixepoch(?, 'subsec')"
          else
            "#{column} + make_interval(secs => #{seconds}) > ?"
          end
        end

        def flag(column, key)
          if sqlite?
            "json_extract(#{column}, '$.#{key}') IN (1, 'true')"
          else
            "#{column}->>'#{key}' = 'true'"
          end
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
      end
    end
  end
end
