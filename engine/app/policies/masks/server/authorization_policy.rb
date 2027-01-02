module Masks
  module Server
    class AuthorizationPolicy < Policy
      include GrantChecks

      uses ClientPolicy
      checks :response_type_is_supported,
             :client_may_use_the_code_grant,
             :pkce_is_present_when_required,
             :challenge_method_is_supported,
             :scopes_are_permitted,
             :resources_are_absolute,
             :resources_are_known,
             :resources_name_one_organization,
             :authorization_details_are_permitted

      delegate :client, :response_type, :requested_scopes, :granted_scopes,
               :code_challenge, :code_challenge_method, :audience, :authorization_details, to: :subject

      private

        def response_type_is_supported
          unless Client::RESPONSE_TYPES.include?(response_type)
            deny!("unsupported_response_type",
                  "only #{Client::RESPONSE_TYPES.join(', ')} is supported",
                  redirectable: true)
          end
        end

        def client_may_use_the_code_grant
          unless client.grants?("authorization_code")
            deny!("unauthorized_client",
                  "this client is not registered for the authorization_code grant",
                  redirectable: true)
          end
        end

        def pkce_is_present_when_required
          return if code_challenge.present?

          if client.public?
            deny!("invalid_request", "a public client must send code_challenge", redirectable: true)
          elsif Current.tenant&.pkce_required
            deny!("invalid_request", "every client sends code_challenge here", redirectable: true)
          end
        end

        def challenge_method_is_supported
          return if code_challenge.blank?

          unless Client::CHALLENGE_METHODS.include?(code_challenge_method)
            deny!("invalid_request",
                  "code_challenge_method must be #{Client::CHALLENGE_METHODS.join(' or ')}",
                  redirectable: true)
          end
        end
    end
  end
end
