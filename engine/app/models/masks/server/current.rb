module Masks
  module Server
    class Current < ActiveSupport::CurrentAttributes
      attribute :tenant, :actor, :origin, :device, :ip_address, :user_agent, :previewing, :organization,
                :authorization_details_declared, :acting_client
    end
  end
end
