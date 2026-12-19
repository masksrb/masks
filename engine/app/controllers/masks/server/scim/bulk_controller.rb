module Masks
  module Server
    module Scim
      class BulkController < ApplicationController
        include ScimEndpoint

        CONTROLLERS = { "Users" => "masks/server/scim/users", "Groups" => "masks/server/scim/groups" }.freeze
        ACTIONS = { "POST" => "create", "PUT" => "replace", "PATCH" => "update", "DELETE" => "destroy" }.freeze
        OWN = /\A(?:action_controller\.|action_dispatch\.request\.|rack\.request\.|rack\.input|RAW_POST_DATA|HTTP_IF_|HTTP_CONTENT_|HTTP_TRANSFER_)/

        before_action :within_payload

        def create
          scim(Scim::Bulk.new(document, base: scim_base) { |resource, id, operation| perform(resource, id, operation) }.to_h)
        end

        private

          def within_payload
            return if request.content_length.to_i <= Scim::Bulk::MAX_PAYLOAD && request.raw_post.bytesize <= Scim::Bulk::MAX_PAYLOAD

            raise Scim::Error.new(:content_too_large, "a bulk request is at most #{Scim::Bulk::MAX_PAYLOAD} bytes", scim_type: "tooMany")
          end

          def perform(resource, id, operation)
            path = { controller: CONTROLLERS.fetch(resource), action: ACTIONS.fetch(operation.method), id: id, format: :json }.compact
            controller = "#{path[:controller]}_controller".camelize.constantize

            status, headers, body = controller.action(path[:action]).call(env_for(operation, path))

            Scim::Bulk::Answer.new(status: status, headers: headers, body: read(body))
          rescue StandardError => e
            ::Rails.error.report(e, handled: true, severity: :error, source: "masks")

            failed = Scim::Error.new(:internal_server_error, "the operation failed")
            Scim::Bulk::Answer.new(status: 500, headers: {}, body: failed.to_h)
          end

          def env_for(operation, path)
            payload = operation.data.nil? ? "" : operation.data.to_json

            request.env.reject { |key, _| OWN.match?(key) }.merge(
              "REQUEST_METHOD" => operation.method,
              "PATH_INFO" => "#{request.path_info.delete_suffix('/').delete_suffix('/Bulk')}#{operation.path}",
              "QUERY_STRING" => "",
              "CONTENT_TYPE" => Scim::MEDIA_TYPE,
              "CONTENT_LENGTH" => payload.bytesize.to_s,
              "rack.input" => StringIO.new(payload),
              "HTTP_IF_MATCH" => operation.version,
              "action_dispatch.request.path_parameters" => path
            ).compact
          end

          def read(body)
            text = +""
            body.each { |part| text << part }
            text.present? ? JSON.parse(text) : {}
          ensure
            body.close if body.respond_to?(:close)
          end
      end
    end
  end
end
