module Masks
  module Server
    class Handshake
      GRANT_TYPES = %w[authorization_code refresh_token].freeze

      attr_reader :name, :redirect_uris, :resource, :scopes, :return_to, :state, :auth_method,
                  :backchannel_logout_uri, :post_logout_redirect_uri

      class << self
        def from_request(request)
          repeated = Rack::Utils.parse_query(request.query_string)
          params = request.params

          new(
            name: params["client_name"],
            redirect_uris: repeated["redirect_uris"] || params["redirect_uris"],
            resource: params["resource"],
            scopes: params["scope"],
            return_to: params["return_to"],
            state: params["state"],
            auth_method: params["token_endpoint_auth_method"],
            backchannel_logout_uri: params["backchannel_logout_uri"],
            post_logout_redirect_uri: params["post_logout_redirect_uri"]
          )
        end

        def from_row(row)
          return nil if row.nil?

          held = row.payload || {}

          new(
            name: held["name"],
            redirect_uris: held["redirect_uris"],
            resource: row.audience.first,
            scopes: row.scopes,
            return_to: row.redirect_uri,
            state: held["state"],
            auth_method: held["auth_method"],
            backchannel_logout_uri: held["backchannel_logout_uri"],
            post_logout_redirect_uri: held["post_logout_redirect_uri"]
          )
        end
      end

      def grant_types
        Scopes.delegable(scopes).any? ? GRANT_TYPES + [ Exchange::GRANT_TYPE ] : GRANT_TYPES
      end

      def canonical
        {
          "name" => name,
          "resource" => resource,
          "scopes" => scopes.sort.join(" "),
          "return_to" => return_to,
          "state" => state,
          "redirect_uris" => redirect_uris.sort,
          "auth_method" => auth_method,
          "backchannel_logout_uri" => backchannel_logout_uri,
          "post_logout_redirect_uri" => post_logout_redirect_uri
        }.compact
      end

      def fingerprint
        Digest::SHA256.hexdigest(canonical.to_json)
      end

      def query_pairs
        pairs = [
          [ "client_name", name ],
          [ "resource", resource ],
          [ "scope", scopes.join(" ") ],
          [ "return_to", return_to ],
          [ "token_endpoint_auth_method", auth_method ]
        ]

        pairs << [ "state", state ] if state
        pairs << [ "backchannel_logout_uri", backchannel_logout_uri ] if backchannel_logout_uri
        pairs << [ "post_logout_redirect_uri", post_logout_redirect_uri ] if post_logout_redirect_uri
        redirect_uris.each { |uri| pairs << [ "redirect_uris", uri ] }
        pairs
      end

      def initialize(name: nil, redirect_uris: nil, resource: nil, scopes: nil,
                     return_to: nil, state: nil, auth_method: nil, backchannel_logout_uri: nil,
                     post_logout_redirect_uri: nil)
        @name = name.to_s.strip.presence || "An application"
        @redirect_uris = Array(redirect_uris).map(&:to_s).reject(&:empty?).uniq
        @resource = resource.to_s
        @scopes = Scopes.list(scopes)
        @return_to = return_to.to_s
        @state = state.presence
        @auth_method = auth_method.to_s.presence || Client::DEFAULT_AUTH_METHOD
        @backchannel_logout_uri = backchannel_logout_uri.to_s.strip.presence
        @post_logout_redirect_uri = post_logout_redirect_uri.to_s.strip.presence
      end

      def origin
        @origin ||= origin_of(resource)
      end

      def pattern?
        Addressing.pattern?(resource)
      end

      def above
        held = Addressing.above(origin) if pattern?

        held if held && ([ return_to ] + redirect_uris).any? { |uri| origin_of(uri) == held }
      end

      def home
        pattern? ? origin_of(return_to) : origin
      end

      def credentials
        return "secret" if Client::SECRET_AUTH_METHODS.include?(auth_method)
        return "key" if auth_method == Client::PRIVATE_KEY_JWT

        "public"
      end

      def usable?
        refusal.nil?
      end

      def refusal
        return @refusal if defined?(@refusal)

        @refusal = check
      end

      def approved(secret, issuer:)
        answer("initial_access_token" => secret, "iss" => issuer)
      end

      def declined
        answer(
          "error" => "access_denied",
          "error_description" => "the person signing in declined"
        )
      end

      private

        def check
          return "a resource is required" if resource.blank?
          return "the resource must be an absolute https URL" if origin.nil?
          return "at least one redirect_uris is required" if redirect_uris.empty?
          return "a return_to is required" if return_to.blank?
          return "a scope is required" if scopes.empty?

          unless Client::AUTH_METHODS.include?(auth_method)
            return "token_endpoint_auth_method must be one of #{Client::AUTH_METHODS.join(', ')}"
          end

          return "return_to must be a whole address, with no #{Addressing::PLACEHOLDER}" if Addressing.pattern?(return_to)

          elsewhere = ([ return_to ] + redirect_uris + Array(backchannel_logout_uri) + Array(post_logout_redirect_uri))
            .reject { |uri| here?(uri) }
          return "everything must share the origin #{origin}: #{elsewhere.join(', ')}" if elsewhere.any?

          nil
        end

        def here?(uri)
          found = origin_of(uri)

          found.present? &&
            (found == origin || (pattern? && (found == Addressing.above(origin) || Addressing.organization([ origin ], found).present?)))
        end

        def answer(pairs)
          uri = URI.parse(return_to)
          query = Rack::Utils.parse_query(uri.query).merge(pairs)
          query["state"] = state if state

          uri.query = Rack::Utils.build_query(query)
          uri.to_s
        end

        def origin_of(value)
          patterned = Addressing.pattern?(value)

          return nil if patterned && !Addressing.usable?(value)

          uri = URI.parse(Addressing.stand_in(value))

          return nil if uri.host.blank? || uri.fragment.present?
          return nil unless uri.scheme == "https" || http?(uri)

          port = ":#{uri.port}" unless uri.port == uri.default_port
          found = "#{uri.scheme}://#{uri.host}#{port}"

          patterned ? Addressing.restore(found) : found
        rescue URI::InvalidURIError
          nil
        end

        def http?(uri)
          return false unless uri.scheme == "http"

          ::Rails.env.local? || Client.loopback?(uri)
        end
    end
  end
end
