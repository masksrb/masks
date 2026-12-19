module Masks
  module Server
    module CallsOut
      extend ActiveSupport::Concern

      private

        def routable!(uri)
          return if ::Rails.env.local?

          Outbound.vetted(uri) || raise(self.class::Refused, "#{called} resolves to an address this server will not call")
        end

        def called
          name
        end
    end
  end
end
