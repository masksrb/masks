module Masks
  module Server
    class Declared
      class Download
        LIFETIME = 10.minutes
        PURPOSE = "tenant/export".freeze

        attr_reader :secrets

        class << self
          def verifier
            Server.message_verifier(PURPOSE)
          end

          def open(token, tenant:)
            held = verifier.verified(token.to_s, purpose: tenant.uuid)

            new(by: held["by"], secrets: held["secrets"] == true) if held.is_a?(Hash)
          end
        end

        def initialize(by:, secrets:)
          @by = by
          @secrets = secrets
        end

        def token(tenant)
          self.class.verifier.generate({ "by" => @by, "secrets" => secrets }, expires_in: LIFETIME, purpose: tenant.uuid)
        end

        def exporter
          Actor.find_by(uuid: @by)
        end
      end
    end
  end
end
