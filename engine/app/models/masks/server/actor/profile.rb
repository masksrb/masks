module Masks
  module Server
    class Actor
      module Profile
        extend ActiveSupport::Concern

        included do
          validate :profile_values_fit, if: :will_save_change_to_profile_values?
        end

        def fill_profile(values)
          fields = ProfileField.where(key: values.keys.map(&:to_s)).index_by(&:key)

          self.profile_values = values.to_h.each_with_object((profile_values || {}).dup) do |(key, value), held|
            field = fields[key.to_s]
            cleaned = field ? field.clean(value) : value

            cleaned.blank? ? held.delete(key.to_s) : held[key.to_s] = cleaned
          end
        end

        def profile_value(field)
          field.read((profile_values || {})[field.key])
        end

        def released_to(client)
          names = client&.released_fields.presence
          return {} if names.nil?

          fields = ProfileField.where(key: names.values).index_by(&:key)

          names.to_h do |name, source|
            next [ name, group_labels ] if source == ProfileField::GROUPS

            [ name, fields[source]&.then { |field| profile_value(field) } ]
          end
        end

        private

          def profile_values_fit
            before = profile_values_in_database || {}
            changed = (profile_values || {}).reject { |key, value| before[key] == value }
            fields = ProfileField.where(key: changed.keys).index_by(&:key)

            changed.each do |key, value|
              problem = fields[key] ? fields[key].problem(value) : "is not a profile field here"
              errors.add(:base, "#{fields[key]&.name || key} #{problem}") if problem
            end
          end
      end
    end
  end
end
