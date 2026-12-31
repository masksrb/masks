module Masks
  module Server
    module CarriesAuthorization
      extend ActiveSupport::Concern

      class_methods do
        def attributes_for(authorization)
          {
            client: authorization.client,
            scopes: Scopes.join(authorization.requested_scopes),
            audience: authorization.audience,
            redirect_uri: authorization.redirect_uri,
            nonce: authorization.nonce,
            code_challenge: authorization.code_challenge,
            code_challenge_method: authorization.code_challenge_method,
            requested_claims: authorization.requested_claims,
            authorization_details: authorization.authorization_details&.as_json,
            jkt: authorization.dpop_jkt,
            payload: {
              "response_type" => authorization.response_type,
              "state" => authorization.state,
              "prompt" => authorization.prompt,
              "max_age" => authorization.max_age,
              "login_hint" => authorization.login_hint,
              "acr_values" => authorization.acr_values.presence,
              "organization" => authorization.organization,
              "user_code" => authorization.user_code,
              "signed" => (true if authorization.signed?),
              "saml" => authorization.saml
            }.compact
          }
        end
      end

      def authorization
        @authorization ||= Authorization.new(
          client_id: client&.client_id,
          redirect_uri: redirect_uri,
          response_type: held("response_type"),
          scope: scopes,
          state: held("state"),
          nonce: nonce,
          code_challenge: code_challenge,
          code_challenge_method: code_challenge_method,
          prompt: Scopes.join(Array(held("prompt"))),
          max_age: held("max_age"),
          login_hint: held("login_hint"),
          acr_values: Scopes.join(Array(held("acr_values"))),
          organization: held("organization"),
          resource: audience,
          claims: requested_claims,
          authorization_details: authorization_details,
          user_code: held("user_code"),
          dpop_jkt: jkt,
          signed: held("signed") == true,
          saml: held("saml")
        )
      end

      def device?
        authorization.device?
      end

      def organization_key
        authorization.organization || authorization.addressed_keys.first
      end

      def saml?
        authorization.saml?
      end

      def scopes_for(actor)
        authorization.scopes_for(actor)
      end
    end
  end
end
