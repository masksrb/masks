module Masks
  module Server
    module Manage
      module Mutations
        class RemoveSshKey < BaseMutation
          requires :support

          argument :uuid, ID
          argument :id, ID

          field :actor, Types::ActorType, null: false

          def resolve(uuid:, id:)
            actor = actor!(uuid)
            held = Masks::Server::SshKey.find_by(id: id, actor_id: actor.id) || refuse!("that actor has no such SSH key")

            held.destroy!
            audit!(Masks::Server::Event::SSH_KEY_REMOVED, actor: actor, name: held.name, fingerprint: held.fingerprint)

            { actor: actor.reload }
          end
        end
      end
    end
  end
end
