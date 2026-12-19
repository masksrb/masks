module Masks
  module Server
    module Federation
      class Http
        OPEN_TIMEOUT = 5
        READ_TIMEOUT = 10
        LIMIT = 64.kilobytes

        attr_reader :name

        def initialize(name)
          @name = name
        end

        def get(url, access_token = nil)
          hash_from(request(url) { |uri| Net::HTTP::Get.new(uri, headers(access_token)) })
        end

        def get_list(url, access_token)
          Array(request(url) { |uri| Net::HTTP::Get.new(uri, headers(access_token)) }).grep(Hash)
        end

        def get_text(url, accept:, limit:)
          response = call(url, ceiling: limit + 1) { |uri| Net::HTTP::Get.new(uri, "Accept" => accept) }

          raise Provider::Refused, "#{name} answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)
          raise Provider::Refused, "#{name} published more than #{limit / 1.kilobyte} KB" if response.body.to_s.bytesize > limit

          response.body.to_s
        end

        def post_json(url, body)
          hash_from(request(url) do |uri|
            Net::HTTP::Post.new(uri, headers.merge("Content-Type" => "application/json")).tap do |post|
              post.body = JSON.generate(body)
            end
          end)
        end

        def post_form(url, form, basic: nil)
          hash_from(request(url) do |uri|
            Net::HTTP::Post.new(uri, headers).tap do |post|
              post.basic_auth(*basic.map { |part| URI.encode_www_form_component(part.to_s) }) if basic
              post.set_form_data(form.compact)
            end
          end)
        end

        private

          def headers(access_token = nil)
            held = { "Accept" => "application/json" }
            held["Authorization"] = "Bearer #{access_token}" if access_token.present?
            held
          end

          def request(url, &)
            response = call(url, ceiling: LIMIT, &)
            parsed = parse(response.body)

            raise Provider::Refused, upstream_error(parsed, response) unless response.is_a?(Net::HTTPSuccess)

            parsed
          end

          def call(url, ceiling:)
            uri = URI.parse(url)

            Outbound.request!(uri, yield(uri), open: OPEN_TIMEOUT, read: READ_TIMEOUT, ceiling: ceiling)
          rescue Outbound::Refused => e
            raise Provider::Unreachable, "#{name} #{e.message}"
          rescue *Outbound::UNREADABLE, URI::InvalidURIError => e
            raise Provider::Unreachable, "#{name} did not answer: #{e.class}"
          end

          def parse(body)
            JSON.parse(body.to_s[0, LIMIT])
          rescue JSON::ParserError
            Rack::Utils.parse_query(body.to_s[0, LIMIT])
          end

          def hash_from(parsed)
            parsed.is_a?(Hash) ? parsed : {}
          end

          def upstream_error(parsed, response)
            held = hash_from(parsed)
            described = [ held["error"], held["error_description"] ].compact.join(": ")

            described.presence || "#{name} answered #{response.code}"
          end
      end
    end
  end
end
