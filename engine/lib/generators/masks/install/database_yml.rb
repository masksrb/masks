module Masks
  module Generators
    class DatabaseYml
      MIGRATIONS = '<%= Masks::Server::Engine.root.join("db/migrate") %>'.freeze
      TOP = /\A(\w[\w-]*):(.*)\z/
      CHILD = /\A  (\S[^:\s]*):(.*)\z/

      attr_reader :changed, :present

      def self.sqlite?(text)
        text.match?(/adapter:\s*sqlite/) && !text.match?(/adapter:\s*postgres/)
      end

      def initialize(text, entry:, prefix:)
        @lines = text.lines(chomp: true)
        @entry = entry
        @prefix = prefix
        @sqlite = self.class.sqlite?(text)
        @changed = []
        @present = []
        add_everywhere
      end

      def to_s
        @lines.join("\n") + "\n"
      end

      private

        def add_everywhere
          environments.reverse_each { |name, first, last| add(name, first, last) }
        end

        def environments
          tops = @lines.each_index.select { |index| @lines[index].match?(TOP) }

          tops.each_with_index.filter_map do |index, position|
            name = @lines[index][TOP, 1]
            next if %w[default].include?(name) || name == @entry

            last = (tops[position + 1] || @lines.size) - 1
            last -= 1 while last > index && @lines[last].strip.empty?
            [ name, index, last ]
          end
        end

        def add(name, first, last)
          body = @lines[(first + 1)..last]
          children = body.each_with_index.filter_map { |line, offset| [ line[CHILD, 1], line[CHILD, 2].to_s.strip, first + 1 + offset ] if line.match?(CHILD) }

          return if children.empty?
          return @present << name if children.any? { |key, _, _| key == @entry }

          anchor = multi?(children) ? anchor_primary(children, name) : wrap_primary(name, first, last)
          last = environments.find { |other, _, _| other == name }[2]

          @lines.insert(last + 1, *entry_lines(name, anchor))
          @changed << name
        end

        def multi?(children)
          key, remainder, _ = children.first

          key != "<<" && (remainder.empty? || remainder.start_with?("&"))
        end

        def anchor_primary(children, name)
          key, remainder, index = children.find { |child, _, _| child == "primary" } || children.first

          return remainder[/&(\S+)/, 1] if remainder.start_with?("&")

          @lines[index] = "  #{key}: &primary_#{name}"
          "primary_#{name}"
        end

        def wrap_primary(name, first, last)
          @lines[(first + 1)..last] = @lines[(first + 1)..last].map { |line| line.strip.empty? ? line : "  #{line}" }
          @lines.insert(first + 1, "  primary: &primary_#{name}")
          "primary_#{name}"
        end

        def database(name)
          @sqlite ? "storage/#{name}_#{@entry}.sqlite3" : "#{@prefix}_#{name}_#{@entry}"
        end

        def entry_lines(name, anchor)
          [
            "  #{@entry}:",
            "    <<: *#{anchor}",
            "    database: #{database(name)}",
            "    migrations_paths: #{MIGRATIONS}",
            "    schema_dump: false"
          ]
        end
    end
  end
end
