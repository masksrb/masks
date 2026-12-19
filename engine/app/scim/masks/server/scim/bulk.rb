module Masks
  module Server
    module Scim
      class Bulk
        Operation = Struct.new(:method, :path, :bulk_id, :version, :data, keyword_init: true)
        Answer = Struct.new(:status, :headers, :body, keyword_init: true)

        REQUEST = "urn:ietf:params:scim:api:messages:2.0:BulkRequest".freeze
        RESPONSE = "urn:ietf:params:scim:api:messages:2.0:BulkResponse".freeze
        MAX_OPERATIONS = 100
        MAX_PAYLOAD = 1.megabyte
        METHODS = %w[POST PUT PATCH DELETE].freeze
        REFERENCE = /\AbulkId:(.+)\z/
        PATH = %r{\A/(Users|Groups)(?:/([^/?#]+))?\z}

        def initialize(document, base:, &perform)
          unless Array(document["schemas"]).include?(REQUEST)
            raise Error.new(:bad_request, "a bulk request names #{REQUEST}", scim_type: "invalidSyntax")
          end

          @base = base
          @perform = perform
          @operations = operations(document["Operations"])
          @most_errors = most_errors(document["failOnErrors"])
          @created_by = creators
          @results = {}
          @ids = {}
          @running = Set.new
          @errors = 0
        end

        def to_h
          @operations.each_index { |index| run(index) }

          { "schemas" => [ RESPONSE ], "Operations" => @results.sort.map(&:last) }
        end

        private

          def operations(given)
            raise Error.new(:bad_request, "a bulk request carries Operations", scim_type: "invalidSyntax") unless given.is_a?(Array)

            if given.size > MAX_OPERATIONS
              raise Error.new(:content_too_large, "a bulk request carries at most #{MAX_OPERATIONS} operations", scim_type: "tooMany")
            end

            given.map do |held|
              raise Error.new(:bad_request, "each operation is an object", scim_type: "invalidSyntax") unless held.is_a?(Hash)

              Operation.new(method: held["method"].to_s.upcase, path: held["path"].to_s, bulk_id: held["bulkId"].presence&.to_s,
                            version: held["version"].presence&.to_s, data: held["data"])
            end
          end

          def most_errors(given)
            return nil if given.nil?
            return given if given.is_a?(Integer) && given.positive?

            raise Error.new(:bad_request, "failOnErrors is a number of errors, 1 or more", scim_type: "invalidValue")
          end

          def creators
            @operations.each_with_index.with_object({}) do |(operation, index), held|
              next unless operation.method == "POST" && operation.bulk_id

              if held.key?(operation.bulk_id)
                raise Error.new(:bad_request, "two operations share the bulkId #{operation.bulk_id}", scim_type: "invalidValue")
              end

              held[operation.bulk_id] = index
            end
          end

          def run(index)
            return if @results.key?(index) || stopped?

            @running << index
            operation = @operations[index]
            answer = attempt(operation)
            return if answer.nil?

            @errors += 1 if answer.status >= 400
            @ids[operation.bulk_id] = answer.body["id"] if operation.method == "POST" && answer.status < 400
            @results[index] = report(operation, answer)
          ensure
            @running.delete(index)
          end

          def stopped?
            @most_errors.present? && @errors >= @most_errors
          end

          def attempt(operation)
            check!(operation)
            settled = operation.dup
            settled.path = operation.path.split("/", -1).map { |part| resolve(part) }.join("/")
            settled.data = resolve_all(operation.data)

            return nil if stopped?

            resource, id = PATH.match(settled.path)&.captures
            settled.data = { "schemas" => [ PATCH ], "Operations" => settled.data } if settled.method == "PATCH" && settled.data.is_a?(Array)

            @perform.call(resource, id, settled)
          rescue Error => e
            return nil if stopped?

            Answer.new(status: e.to_h["status"].to_i, headers: {}, body: e.to_h)
          end

          def check!(operation)
            unless METHODS.include?(operation.method)
              raise Error.new(:bad_request, "an operation's method is POST, PUT, PATCH, or DELETE", scim_type: "invalidSyntax")
            end

            match = PATH.match(operation.path)

            if match.nil? || (operation.method == "POST") != match[2].nil?
              raise Error.new(:bad_request, "#{operation.method} #{operation.path} is not an operation on a User or a Group", scim_type: "invalidPath")
            end

            return unless operation.method == "POST" && operation.bulk_id.nil?

            raise Error.new(:bad_request, "a POST carries a bulkId", scim_type: "invalidValue")
          end

          def resolve_all(value)
            case value
            when Hash then value.transform_values { |held| resolve_all(held) }
            when Array then value.map { |held| resolve_all(held) }
            when String then resolve(value)
            else value
            end
          end

          def resolve(value)
            bulk_id = REFERENCE.match(value)&.[](1)
            return value if bulk_id.nil?

            index = @created_by[bulk_id]
            raise unresolved("no POST in this request has the bulkId #{bulk_id}") if index.nil?
            raise unresolved("the bulkId #{bulk_id} refers back to this operation") if @running.include?(index)

            run(index)

            @ids[bulk_id] || raise(unresolved("the operation with the bulkId #{bulk_id} created nothing"))
          end

          def unresolved(message)
            Error.new(:conflict, message, scim_type: "invalidValue")
          end

          def report(operation, answer)
            succeeded = answer.status < 400

            {
              "method" => operation.method,
              "bulkId" => operation.bulk_id,
              "version" => (answer.body.dig("meta", "version") if succeeded),
              "location" => location(operation, answer, succeeded),
              "status" => answer.status.to_s,
              "response" => (answer.body unless succeeded)
            }.compact
          end

          def location(operation, answer, succeeded)
            held = answer.body.dig("meta", "location") if succeeded
            return held if held || operation.method == "POST" || !operation.path.match?(PATH)

            path = operation.path.sub(%r{/bulkId:(.+)\z}) { "/#{@ids[Regexp.last_match(1)]}" }

            "#{@base}#{path}" unless path.end_with?("/")
          end
      end
    end
  end
end
