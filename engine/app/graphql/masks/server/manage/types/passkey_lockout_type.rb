module Masks
  module Server
    module Manage
      module Types
        class PasskeyLockoutType < BaseObject
          field :refused, Integer, null: false,
                                   description: "Actors who have at least one passkey the rules refuse."
          field :locked_out, Integer, null: false,
                                      description: "Actors who can sign in without the rules, and cannot with them."
          field :managers_locked_out, Integer, null: false,
                                               description: "Managers among the actors who are locked out."
          field :every_manager, Boolean, null: false, method: :every_manager?,
                                         description: "Whether no manager could sign in. A policy that covers managers cannot be saved like this."
        end
      end
    end
  end
end
