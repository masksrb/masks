module Masks
  module Server
    class Client
      module Redirects
        extend ActiveSupport::Concern

        included do
          validate :redirect_uris_are_usable
          validate :post_logout_redirect_uris_are_usable
          validate :backchannel_logout_uri_is_usable
          validate :metadata_uris_are_usable
          validate :patterns_come_with_an_approval

          normalizes(*METADATA_URIS, with: ->(value) { value.to_s.strip.presence })
        end

        class_methods do
          def loopback?(uri)
            host = uri.host.to_s

            LOOPBACK.include?(host) || host.end_with?(".localhost")
          end

          def patterns
            active.approved.where(dynamic: false, enrolled_by_id: nil)
              .where(Dialect.includes_like("clients.resources"), "%#{Addressing::PLACEHOLDER}%")
              .pluck(:resources).flatten.select { |value| Addressing.usable?(value) }.uniq
          end
        end

        def redirect_uri?(candidate)
          return false if Addressing.pattern?(candidate)

          redirect_uris.include?(candidate.to_s) || redirect_uris.any? { |registered| same_loopback?(registered, candidate.to_s) } ||
            addressed?(redirect_uris, candidate)
        end

        def post_logout_redirect_uri?(candidate)
          return false if Addressing.pattern?(candidate)

          post_logout_redirect_uris.include?(candidate.to_s) || addressed?(post_logout_redirect_uris, candidate)
        end

        def patterned?
          approved? && !dynamic? && enrolled_by_id.nil?
        end

        def redirects?
          saml? || (grant_types & REDIRECTED_GRANT_TYPES).any?
        end

        def redirect_hosts
          redirect_uris.filter_map { |value| SectorIdentifier.host(value) }.uniq
        end

        def link(field)
          value = public_send(field)

          value if LINKS.include?(field) && value.present? && web_uri_refusal(value).nil?
        end

        def notified_on_logout?
          backchannel_logout_uri.present?
        end

        def logout_address(organization = nil, above: false)
          return backchannel_logout_uri unless Addressing.pattern?(backchannel_logout_uri)
          return nil unless patterned?
          return (Addressing.above(backchannel_logout_uri) if front_door?) if above
          return nil unless Organization.active.exists?(key: organization.to_s)

          Addressing.fill(backchannel_logout_uri, organization)
        end

        def front_door?
          above = Array(resources).select { |value| Addressing.usable?(value) }.map { |value| Addressing.above(value)[%r{\Ahttps?://[^/?#]+}] }

          above.any? && Array(redirect_uris).any? { |uri| above.include?(uri.to_s[%r{\Ahttps?://[^/?#]+}]) }
        end

        private

          def addressed?(held, candidate)
            patterned? && !Addressing.pattern?(candidate) && Addressing.organization(held, candidate).present?
          end

          def patterns_come_with_an_approval
            %i[redirect_uris post_logout_redirect_uris resources backchannel_logout_uri].each do |field|
              held = Array(public_send(field)).select { |value| Addressing.pattern?(value) }

              next if held.empty?

              if !patterned?
                errors.add(field, "may hold #{Addressing::PLACEHOLDER} only on a connection somebody approved")
              elsif will_save_change_to_attribute?(field) && !will_save_change_to_approved_at?
                errors.add(field, "may gain #{Addressing::PLACEHOLDER} only when the connection is approved")
              elsif (unusable = held.reject { |value| Addressing.usable?(value) }).any?
                errors.add(field, "must hold #{Addressing::PLACEHOLDER} once, as the whole first label of the host: #{unusable.join(', ')}")
              end
            end
          end

          def redirect_uris_are_usable
            if redirect_uris.blank?
              errors.add(:redirect_uris, "must include at least one URI") if redirects?
              return
            end

            redirect_uris.each { |value| redirect_refusal(:redirect_uris, value) }
          end

          def post_logout_redirect_uris_are_usable
            Array(post_logout_redirect_uris).each { |value| redirect_refusal(:post_logout_redirect_uris, value) }
          end

          def backchannel_logout_uri_is_usable
            return if backchannel_logout_uri.blank?

            return if Addressing.pattern?(backchannel_logout_uri) && !Addressing.usable?(backchannel_logout_uri)

            refusal = web_uri_refusal(Addressing.stand_in(backchannel_logout_uri), fetched: true)
            errors.add(:backchannel_logout_uri, refusal) if refusal
          end

          def metadata_uris_are_usable
            METADATA_URIS.each do |field|
              value = public_send(field)

              next if value.blank? || !will_save_change_to_attribute?(field)

              refusal = web_uri_refusal(value, fetched: field == :logo_uri)
              errors.add(field, refusal) if refusal
            end
          end

          def redirect_refusal(attribute, value)
            return if Addressing.pattern?(value) && !Addressing.usable?(value)

            uri = URI.parse(Addressing.stand_in(value))

            if uri.fragment.present?
              errors.add(attribute, "must not contain a fragment: #{value}")
            elsif uri.scheme.blank?
              errors.add(attribute, "must be absolute: #{value}")
            elsif SCRIPTED_SCHEMES.include?(uri.scheme.downcase)
              errors.add(attribute, "must not use the #{uri.scheme.downcase} scheme: #{value}")
            elsif uri.scheme.casecmp?("http") && !self.class.loopback?(uri) && !::Rails.env.local?
              errors.add(attribute, "must use https unless it is loopback: #{value}")
            end
          rescue URI::InvalidURIError
            errors.add(attribute, "is not a URI: #{value}")
          end

          def same_loopback?(registered, candidate)
            held = URI.parse(registered)
            asked = URI.parse(candidate)

            [ held, asked ].all? { |uri| uri.instance_of?(URI::HTTP) && uri.userinfo.nil? && uri.fragment.nil? } &&
              (LOOPBACK_LITERALS.include?(held.hostname) || any_port_localhost?(registered, held)) &&
              held.hostname == asked.hostname && held.path == asked.path && held.query == asked.query
          rescue URI::InvalidURIError
            false
          end

          def any_port_localhost?(registered, held)
            held.hostname == "localhost" && !registered.match?(%r{\A[a-z]+://[^/?#]*:\d}i)
          end

          def web_uri_refusal(value, fetched: false)
            return "must be at most #{URI_LIMIT} characters" if value.length > URI_LIMIT

            uri = URI.parse(value)

            if !uri.is_a?(URI::HTTP)
              "must be an http or https URL"
            elsif uri.host.blank?
              "must be absolute"
            elsif uri.userinfo.present?
              "must not carry a username or password"
            elsif fetched && uri.fragment.present?
              "must not contain a fragment"
            elsif fetched && dynamic? && !::Rails.env.local?
              dynamic_fetch_refusal(uri)
            elsif uri.scheme == "http" && !self.class.loopback?(uri) && !::Rails.env.local?
              "must use https unless it is loopback"
            end
          rescue URI::InvalidURIError
            "is not a URI"
          end

          def dynamic_fetch_refusal(uri)
            return "must not point at a loopback address" if self.class.loopback?(uri)

            "must use https" unless uri.scheme == "https"
          end
      end
    end
  end
end
