module Masks
  module Server
    module Manage
      module Types
        class SshKeyType < BaseObject
          description "A public key an actor signs in to Linux servers with. LDAP serves it as sshPublicKey."

          field :id, ID, null: false
          field :name, String, null: false
          field :public_key, String, null: false
          field :fingerprint, String, null: false, description: "The SHA-256 fingerprint, as ssh-keygen prints it."
          field :created_at, GraphQL::Types::ISO8601DateTime, null: false
        end
      end
    end
  end
end
