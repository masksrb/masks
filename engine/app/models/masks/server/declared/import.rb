module Masks
  module Server
    class Declared
      class Import
        LIMIT = 8.megabytes
        MISSHAPEN = [ TypeError, ArgumentError, NoMethodError, ActiveRecord::ActiveRecordError ].freeze

        Change = Data.define(:section, :key, :added, :settings)
        Result = Data.define(:changes, :missing, :messages)

        class << self
          def uploaded(tenant, file, by:)
            new(tenant, file.read(LIMIT + 1), source: :upload, by: by)
          end

          def from_operator(tenant, text)
            new(tenant, text, source: :operator)
          end

          def parse(text)
            raise Invalid, "the file is larger than #{LIMIT / 1.megabyte} MB" if text.to_s.bytesize > LIMIT

            document = YAML.safe_load(text.to_s.dup.force_encoding(Encoding::UTF_8), aliases: false)
            raise Invalid, "the file must be a mapping of settings" unless document.is_a?(Hash)
            raise Invalid, "the file is empty" if document.empty?

            document
          rescue Psych::Exception, EncodingError
            raise Invalid, "the file is not YAML masks can read"
          end
        end

        def initialize(tenant, text, source:, by: nil)
          @tenant = tenant
          @document = self.class.parse(text)
          @source = source
          @by = by
        end

        def preview
          result = nil

          inside do |tenant|
            result = apply(tenant, preview: true)
            raise ActiveRecord::Rollback
          end

          result
        end

        def apply!
          inside do |tenant|
            apply(tenant, preview: false).tap do |result|
              Event.record!(Event::TENANT_IMPORTED, actor: nil, by: @by, changes: result.changes.size, missing: result.missing.size)
            end
          end
        end

        private

          def inside
            Tenancy.switch(@tenant) do
              tenant = Tenant.find(@tenant.id)

              Current.set(tenant: tenant, actor: @by) do
                ApplicationRecord.transaction(requires_new: true) { yield tenant }
              end
            end
          end

          def apply(tenant, preview:)
            source = Source.public_send(@source)
            before = snapshot(tenant)
            Applier.new(tenant, @document, source).apply!

            Result.new(
              changes: compared(before, snapshot(Tenant.find(tenant.id))),
              missing: source.missing,
              messages: source.lines.map(&(preview ? :preview : :text))
            )
          rescue *MISSHAPEN => e
            ::Rails.logger.warn("masks: an imported file was refused: #{e.class} at #{e.backtrace&.first}")
            raise Invalid, "the file holds a value masks cannot use"
          end

          def snapshot(tenant)
            Export.new(tenant, secrets: true).document
          end

          def compared(before, after)
            settings = after.keys - Keys::SECTIONS
            changed = (settings | (before.keys - Keys::SECTIONS)).reject { |name| before[name] == after[name] }
            found = changed.any? ? [ Change.new(section: "tenant", key: nil, added: false, settings: changed) ] : []

            found + Keys::SECTIONS.flat_map { |section| compared_section(section, before[section] || {}, after[section] || {}) }
          end

          def compared_section(section, before, after)
            after.filter_map do |key, held|
              next Change.new(section: section, key: key, added: true, settings: []) unless before.key?(key)

              names = (held.keys | before[key].keys).reject { |name| held[name] == before[key][name] }
              Change.new(section: section, key: key, added: false, settings: names) if names.any?
            end
          end
      end
    end
  end
end
