module Masks
  module Rails
    class Visit
      REQUESTS = "masks_requests".freeze
      HANDSHAKES = "masks_handshakes".freeze
      FAREWELLS = "masks_farewells".freeze
      ISSUED_BY = "iss".freeze
      IDENTITY = [
        "sub", "sid", "name", "preferred_username", "email", "email_verified", "tenant",
        "picture", Masks::Client::Claims::AVATARS, Masks::Client::Claims::ORGANIZATION,
        Masks::Client::Claims::ORGANIZATIONS
      ].freeze

      def self.local_path(value)
        path = value.to_s

        return nil unless path.start_with?("/")
        return nil if path.match?(/[\x00-\x20\x7f\\]/)

        uri = URI.parse(path)

        return nil if uri.scheme || uri.host || uri.userinfo || !uri.path.start_with?("/") || uri.path.start_with?("//")

        [ uri.path, uri.query ].compact.join("?")
      rescue URI::InvalidURIError
        nil
      end

      attr_reader :request, :config

      def initialize(request, config = Masks::Rails.config)
        @request = request
        @config = config
      end

      def session
        @session ||= config.session_for(request)
      end

      def issuer
        config.issuer_for(request).to_s
      end

      def cache
        @cache ||= Cache.new(config.cache)
      end

      def requests
        @requests ||= tracker(REQUESTS)
      end

      def handshakes
        @handshakes ||= tracker(HANDSHAKES)
      end

      def farewells
        @farewells ||= tracker(FAREWELLS)
      end

      def held
        @held ||= issued_here(cookies.read) || {}
      end

      def tokens
        return @tokens if defined?(@tokens)

        if held.present? && departed?
          forget
          return nil
        end

        @tokens = Masks::Client::Tokens.from_h(held)
      end

      def store(tokens, identity: nil)
        kept = tokens.to_h.except("id_token")
        kept.delete("token_type") if kept["token_type"] == "Bearer"
        kept["identity"] = (remembered(identity) if identity) || held["identity"]
        kept["signed_in_at"] = held["signed_in_at"] || Cache.now
        kept[ISSUED_BY] = issuer

        cookies.write(kept.compact)
        @held = kept.compact
        @tokens = tokens
        @masked = nil
      end

      def forget
        cookies.clear
        @held = {}
        @tokens = nil
        @masked = nil
      end

      def memberships
        Masks::Client::Claims.new(tokens ? session.userinfo(tokens).to_h : {})
      end

      def masked
        @masked ||= if tokens
          Masked.new(
            claims: Masks::Client::Claims.new(held["identity"] || {}), scopes: tokens.scopes, config: config,
            signed_in: signed_in?, access_token: tokens.access_token, expires_at: tokens.expires_at,
            account_url: account_url
          )
        else
          Masked.nobody(config)
        end
      end

      def configured?
        config.configured?(request)
      end

      def signed_in?
        tokens.present? && !tokens.expired?
      end

      def authenticated?
        configured? && (signed_in? || (tokens.present? && refresh!))
      end

      def refresh!
        return false unless configured? && tokens

        spent = tokens.refresh_token

        if spent.nil?
          forget
          return false
        end

        renewal = begin
          cache.renew(issuer, spent) { renewal(spent) }
        rescue Masks::Client::Unavailable
          Renewal.unreachable
        end

        case renewal.outcome
        when :renewed
          before = held["identity"]
          store(renewal.tokens, identity: renewal.identity)
          config.signed_in!(request, masked) if held["identity"] != before
          true
        when :unregistered
          disconnect!
          false
        when :refused
          forget
          false
        else
          false
        end
      end

      def registration
        Masks::Client::Registration.held(config.issuer_for(request), config.credentials_for(request))
      end

      def registered?
        known = registration

        known.nil? || known.known?
      rescue Masks::Client::Error
        true
      end

      def disconnect!
        return false unless configured? && config.can_forget?

        config.forget!(request)
        forget

        true
      end

      def reconnect!
        return false if registered?

        disconnect!
      end

      def login_url(return_to: nil, organization: nil, privilege: nil, max_age: nil, session_transfer_token: nil)
        query = {
          "return_to" => self.class.local_path(return_to),
          "organization" => Masks::Client::Session.organization_key(organization),
          "privilege" => Array(privilege).join(" ").presence,
          "max_age" => (max_age.to_i if max_age.to_i.positive?),
          "session_transfer_token" => session_transfer_token.presence
        }.compact

        query.empty? ? routes.start_path : "#{routes.start_path}?#{URI.encode_www_form(query)}"
      end

      def handshake_path
        routes.handshake_path
      end

      def account_url
        "#{issuer.chomp('/')}/"
      rescue Configuration::Unconfigured
        nil
      end

      def after_sign_out_path
        self.class.local_path(config.after_sign_out) || "/"
      end

      def sign_out_upstream
        return nil unless configured?

        session.end_session_url(
          post_logout_redirect_uri: config.post_logout_redirect_uri_for(request),
          state: farewells.open.id
        )
      rescue Masks::Client::Error
        farewells.clear!
        nil
      end

      def referring_path
        return nil if request.referer.blank?

        self.class.local_path(URI.parse(request.referer).request_uri)
      rescue URI::InvalidURIError
        nil
      end

      private

        def routes
          Engine.routes.url_helpers
        end

        def cookies
          SessionCookies.new(request)
        end

        def tracker(key)
          Masks::Client::Tracker.new(Masks::Client::Stores::Session.new(request.session, key))
        end

        def issued_here(read)
          return nil unless read.is_a?(Hash)

          read if ActiveSupport::SecurityUtils.secure_compare(read[ISSUED_BY].to_s, issuer) && member_here?(read)
        rescue Configuration::Unconfigured
          nil
        end

        def remembered(identity)
          kept = identity.slice(*IDENTITY)

          config.front_door?(request) ? kept.except(Masks::Client::Claims::ORGANIZATIONS) : kept
        end

        def member_here?(read)
          asked = config.organization_for(request).to_s
          held = read.dig("identity", Masks::Client::Claims::ORGANIZATION)

          return held.blank? if config.front_door?(request)
          return true if asked.empty?

          held.is_a?(Hash) && [ held["key"], held["id"] ].compact.map(&:to_s).include?(asked)
        end

        def departed?
          identity = held["identity"]

          return false unless identity.is_a?(Hash)

          cache.departed?(issuer, identity, since: held["signed_in_at"].to_i)
        rescue Configuration::Unconfigured
          false
        end

        def refreshed_identity(tokens)
          known = held["identity"]

          return nil unless known.is_a?(Hash)

          profile = session.profile(tokens)

          return nil if profile.empty? || profile["sub"].to_s != known["sub"].to_s

          known.merge(remembered(profile))
        end

        def renewal(spent)
          refreshed = session.refresh(spent, resource: config.resource_for(request))
          refreshed = Masks::Client::Tokens.from_h(refreshed.to_h.merge("refresh_token" => spent)) if refreshed.refresh_token.nil?

          Renewal.renewed(refreshed, refreshed_identity(refreshed))
        rescue Masks::Client::Unregistered
          Renewal.unregistered
        rescue Masks::Client::Refused => e
          e.status.to_i >= 500 || e.status.to_i == 429 ? Renewal.unreachable : Renewal.refused
        rescue Masks::Client::Error
          Renewal.unreachable
        end
    end
  end
end
