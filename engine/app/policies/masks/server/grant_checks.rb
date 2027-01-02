module Masks
  module Server
    module GrantChecks
      private

        def client_is_known
          deny!("invalid_client", "no client is registered with that client_id") if client.nil?
        end

        def scopes_are_permitted
          refused = client.refused_scopes(requested_scopes)

          if refused.any?
            deny!("invalid_scope",
                  "this client may not request #{refused.join(', ')}",
                  redirectable: true)
          end

          if granted_scopes.empty?
            deny!("invalid_scope", "no scope was requested", redirectable: true)
          end
        end

        def authorization_details_are_permitted
          authorization_details&.check!(client)
        rescue AuthorizationDetails::Invalid => e
          deny!("invalid_authorization_details", e.message, redirectable: true)
        end

        def resources_are_known
          strangers = audience.reject { |value| client.may_target?(value) }

          if strangers.any?
            deny!("invalid_target",
                  "no app on this server is registered for #{strangers.join(', ')}",
                  redirectable: true)
          end
        end

        def resources_name_one_organization
          keys = subject.addressed_keys

          if keys.many?
            deny!("invalid_target", "one token is for one organization, and these resources belong to #{keys.join(' and ')}",
                  redirectable: true)
          end

          named = subject.organization

          return if named.blank? || keys.empty? || keys == [ named ]

          deny!("invalid_target", "that resource belongs to #{keys.first}, and the request names #{named}", redirectable: true)
        end

        def resources_are_absolute
          audience.each do |value|
            uri = URI.parse(value)

            if uri.scheme.blank? || uri.host.blank? || uri.fragment.present?
              deny!("invalid_target",
                    "resource must be an absolute URI without a fragment: #{value}",
                    redirectable: true)
            end
          rescue URI::InvalidURIError
            deny!("invalid_target", "resource is not a URI: #{value}", redirectable: true)
          end
        end
    end
  end
end
