require "rack/oauth2"

module Rack
  module OAuth2
    module Server
      class Token
        module Extension
          class Approval < Abstract::Handler
            GRANT_TYPE_URN = "urn:masks:params:oauth:grant-type:approval".freeze

            class << self
              def grant_type_for?(grant_type)
                grant_type == GRANT_TYPE_URN
              end
            end

            def _call(env)
              @request = Request.new(env)
              @response = Response.new(request)
              super
            end

            class Request < Token::Request
              attr_required :refresh_token, :assertion

              def initialize(env)
                super

                @grant_type = GRANT_TYPE_URN
                @refresh_token = params["refresh_token"]
                @assertion = params["assertion"]

                attr_missing!
              end
            end
          end
        end
      end
    end
  end
end
