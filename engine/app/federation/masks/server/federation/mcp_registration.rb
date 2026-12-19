module Masks
  module Server
    module Federation
      class McpRegistration
        PROTECTED_RESOURCE_PATH = "/.well-known/oauth-protected-resource".freeze
        AUTHORIZATION_SERVER_PATHS = %w[/.well-known/oauth-authorization-server /.well-known/openid-configuration].freeze
        SECRET_METHODS = [ Provider::CLIENT_SECRET_BASIC, Provider::CLIENT_SECRET_POST ].freeze

        attr_reader :provider, :http

        delegate :name, :resource_url, to: :provider

        def initialize(provider, http)
          @provider = provider
          @http = http
        end

        def perform!(callback:)
          server = authorization_server
          raise Provider::Untrusted, "#{name}'s authorization server does not offer PKCE with S256" unless Array(server["code_challenge_methods_supported"]).include?("S256")
          raise Provider::Untrusted, "#{name}'s authorization server does not let clients register themselves" if server["registration_endpoint"].blank?

          registered = http.post_json(server["registration_endpoint"],
                                      "client_name" => "masks for #{Current.tenant&.name || name}",
                                      "redirect_uris" => [ callback ],
                                      "grant_types" => %w[authorization_code refresh_token],
                                      "response_types" => %w[code],
                                      "token_endpoint_auth_method" => offered_method(server))

          raise Provider::Untrusted, "#{name}'s authorization server registered no client_id" if registered["client_id"].blank?

          provider.assign_attributes(
            issuer: server["issuer"].to_s.chomp("/").presence,
            authorization_url: server["authorization_endpoint"],
            token_url: server["token_endpoint"],
            registration_url: server["registration_endpoint"],
            client_id: registered["client_id"],
            client_secret: registered["client_secret"].presence,
            token_auth_method: registered["client_secret"].present? ? registered_method(registered) : Provider::PUBLIC,
            registered_at: Time.current
          )

          provider
        end

        private

          def authorization_server
            base = Array(protected_resource["authorization_servers"]).first.to_s.chomp("/")

            raise Provider::Untrusted, "#{resource_url} names no authorization server" if base.blank?

            uri = Provider.usable_uri(base)
            raise Provider::Untrusted, "#{resource_url} names an authorization server that is not a URL" if uri.nil?

            first_document(authorization_server_urls(uri)) do |document|
              document["issuer"].to_s.chomp("/") == base && document["authorization_endpoint"].present?
            end || raise(Provider::Untrusted, "#{base} publishes no authorization server metadata")
          end

          def protected_resource
            uri = Provider.usable_uri(resource_url)
            raise Provider::Untrusted, "#{name} has no MCP server URL" if uri.nil?

            path = uri.path.to_s.chomp("/")
            urls = [ "#{origin_of(uri)}#{PROTECTED_RESOURCE_PATH}#{path}" ]
            urls << "#{origin_of(uri)}#{PROTECTED_RESOURCE_PATH}" if path.present?

            first_document(urls) { |document| Array(document["authorization_servers"]).any? } ||
              raise(Provider::Untrusted, "#{resource_url} publishes no protected resource metadata")
          end

          def first_document(urls)
            urls.each do |url|
              document = http.get(url)
              return document if yield(document)
            rescue Provider::Refused
              next
            end

            nil
          end

          def authorization_server_urls(uri)
            path = uri.path.to_s.chomp("/")
            origin = origin_of(uri)

            AUTHORIZATION_SERVER_PATHS.flat_map do |well_known|
              path.present? ? [ "#{origin}#{well_known}#{path}", "#{origin}#{path}#{well_known}" ] : [ "#{origin}#{well_known}" ]
            end
          end

          def origin_of(uri)
            port = uri.port == uri.default_port ? "" : ":#{uri.port}"

            "#{uri.scheme}://#{uri.host}#{port}"
          end

          def offered_method(server)
            offered = Array(server["token_endpoint_auth_methods_supported"]).presence || [ Provider::CLIENT_SECRET_BASIC ]

            (SECRET_METHODS & offered).first || Provider::PUBLIC
          end

          def registered_method(registered)
            named = registered["token_endpoint_auth_method"]

            SECRET_METHODS.include?(named) ? named : Provider::CLIENT_SECRET_POST
          end
      end
    end
  end
end
