module Masks
  module Server
    module Captchas
      class Prosopo < Captcha
        WIDGET = "https://js.prosopo.io".freeze
        SERVERS = [ "https://*.prosopo.io", "https://prosopoimages.b-cdn.net" ].freeze

        self.label = "Prosopo Procaptcha"
        self.signup_url = "https://portal.prosopo.io"

        hosts script: [ WIDGET, "blob:", "'wasm-unsafe-eval'" ], frame: WIDGET, connect: SERVERS, image: SERVERS

        private

          def verify(token, ip_address:, action:)
            answer = post_json("https://api.prosopo.io/siteverify", { secret: secret, token: token, ip: ip_address })

            Verdict.new(passed: answer["verified"] == true, hostname: (answer["hostname"] unless answer["testKey"] == true))
          end
      end
    end
  end
end
