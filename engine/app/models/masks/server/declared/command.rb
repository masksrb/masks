module Masks
  module Server
    class Declared
      class Command
        class Misused < StandardError; end

        USAGE = <<~TEXT.freeze
          usage: bin/tenant export [--tenant <subdomain>] [--with-secrets] [<file>]
                 bin/tenant import [--tenant <subdomain>] [--apply] <file>

            export   write one tenant's settings to a new file, or to standard output without one
            import   show what a file changes, and change it with --apply

          Name the tenant when this server serves more than one. Use - as the file to import from standard input.
        TEXT

        class << self
          def run(arguments, input: $stdin, out: $stdout, err: $stderr)
            new(input, out, err).call(arguments)
            0
          rescue Invalid => e
            err.puts "masks: #{e.message}"
            1
          rescue Misused
            err.puts USAGE
            64
          end
        end

        def initialize(input, out, err)
          @input = input
          @out = out
          @err = err
        end

        def call(arguments)
          command, *rest = arguments
          flags, files = sorted(rest)
          raise Misused if files.size > 1

          case command
          when "export" then export(files.first, **allowed(flags, :tenant, :secrets))
          when "import" then import(files.first || raise(Misused), **allowed(flags, :tenant, :apply))
          else raise Misused
          end
        end

        private

          def sorted(rest)
            flags = {}
            files = []

            while (given = rest.shift)
              case given
              when "--tenant" then flags[:tenant] = rest.shift || raise(Misused)
              when "--with-secrets" then flags[:secrets] = true
              when "--apply" then flags[:apply] = true
              when /\A--/ then raise Misused
              else files << given
              end
            end

            [ flags, files ]
          end

          def allowed(flags, *names)
            raise Misused if (flags.keys - names).any?

            flags
          end

          def chosen(subdomain)
            return Tenant.active.find_by(subdomain: subdomain) || raise(Invalid, "no tenant called #{subdomain}") if subdomain

            pinned = Tenant.pinned
            served = pinned ? Tenant.active.where(subdomain: pinned).to_a : Tenant.active.to_a

            served.one? ? served.first : raise(Invalid, "name one tenant with --tenant")
          end

          def export(file, tenant: nil, secrets: false)
            tenant = chosen(tenant)
            text = Export.new(tenant, secrets: secrets).to_yaml

            written = file ? File.open(file, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |io| io.write(text) } : @out.write(text)
            Tenancy.switch(tenant) { Event.record!(Event::TENANT_EXPORTED, actor: nil, by: nil, secrets: secrets) } if written

            @err.puts "masks: wrote #{tenant.subdomain} to #{file}" if file
          rescue SystemCallError => e
            raise Invalid, "#{file} cannot be written: #{e.class}. Name a file that does not exist yet"
          end

          def import(file, tenant: nil, apply: false)
            tenant = chosen(tenant)
            import = Import.from_operator(tenant, read(file))
            result = apply ? import.apply! : import.preview

            result.changes.each { |change| @out.puts described(change) }
            result.messages.each { |line| @out.puts line }
            result.missing.each { |missing| @out.puts unfilled(missing) }
            @out.puts closing(tenant, result, apply)
          end

          def read(file)
            file == "-" ? @input.read(Import::LIMIT + 1).to_s : File.binread(file, Import::LIMIT + 1).to_s
          rescue SystemCallError => e
            raise Invalid, "#{file} cannot be read: #{e.class}"
          end

          def described(change)
            named = [ change.section.humanize(capitalize: false), change.key ].compact.join(" ")

            change.added ? "adds #{named}" : "changes #{named}: #{change.settings.join(', ')}"
          end

          def unfilled(missing)
            "missing #{missing}#{", which the file reads from #{missing.variable}" if missing.variable}"
          end

          def closing(tenant, result, applied)
            return "masks: #{tenant.subdomain} already matches the file." if result.changes.empty? && result.messages.empty?

            applied ? "masks: imported the file into #{tenant.subdomain}." : "masks: nothing has changed yet. Run it again with --apply to import the file."
          end
      end
    end
  end
end
