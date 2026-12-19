module Masks
  module Server
    module Manage
      module Mutations
        class BaseMutation < GraphQL::Schema::Mutation
          class_attribute :level, instance_accessor: false, default: :owner
          class_attribute :level_declared, instance_accessor: false, default: false

          class_attribute :person_only, instance_accessor: false, default: false

          def self.requires(level, person: false)
            raise ArgumentError, "no manage level called #{level}" unless ManageRoles::LEVELS.key?(level)

            self.level = level
            self.level_declared = true
            self.person_only = person
          end

          def authorized?(**arguments)
            refuse!("#{field.name} needs a person, and this token belongs to a client") if self.class.person_only && viewer.nil?

            return super if ManageRoles.permits?(roles, self.class.level)

            refuse!("#{field.name} needs #{ManageRoles::LEVELS.fetch(self.class.level).join(' or ')}")
          end

          private

            def roles
              context[:roles] || []
            end

            def owner?
              ManageRoles.owner?(roles)
            end

            def needs!(level, doing)
              return if ManageRoles.permits?(roles, level)

              refuse!("#{doing} needs #{ManageRoles::LEVELS.fetch(level).join(' or ')}")
            end

            def managed!(actor)
              return actor if owner? || self?(actor) || !actor.manages?

              refuse!("only an owner can change another manager")
            end

            def granting!(scopes)
              return if owner?

              held = ManageRoles.owner_only(scopes)

              refuse!("only an owner can hand out #{Scopes.join(held)}") if held.any?
            end

            def viewer
              context[:actor]
            end

            def self?(actor)
              viewer.present? && actor.id == viewer.id
            end

            def acting_name
              viewer&.identifier || context[:client].name
            end

            def refuse!(message)
              raise GraphQL::ExecutionError, message
            end

            def audit!(action, actor: nil, client: nil, **details)
              Masks::Server::Event.record!(action, actor: actor, by: viewer, client: client, **details)
            end

            def actor!(uuid)
              managed!(Actor.find_by(uuid: uuid) || refuse!("no actor with that uuid"))
            end

            def client!(client_id)
              client = Client.find_by(client_id: client_id) || refuse!("no client with that client_id")

              if !owner? && ManageRoles.owner_only(Scopes.union(client.allowed_scopes, client.required_scopes, client.manage_roles)).any?
                refuse!("only an owner can change a client that can carry a manage or provisioning scope")
              end

              client
            end

            def device!(id)
              device = Masks::Server::Device.find_by(id: id) || refuse!("no device with that id")

              return device if owner?

              others = Masks::Server::Session.live.where(device: device).where.not(actor_id: viewer&.id).includes(:actor)
              refuse!("only an owner can act on a device another manager is signed in on") if others.any? { |held| held.actor.manages? }

              device
            end

            def provider!(key)
              Masks::Server::Provider.find_by(key: key) || refuse!("no provider keyed #{key}")
            end

            def sign_in_policy!(key)
              Masks::Server::SignInPolicy.find_by(key: key) || refuse!("no sign-in policy keyed #{key}")
            end

            def sender!(key)
              Masks::Server::Sender.find_by(key: key) || refuse!("no sender keyed #{key}")
            end

            def group!(key)
              Masks::Server::Group.find_by(key: key) || refuse!("no group keyed #{key}")
            end

            def profile_field!(key)
              Masks::Server::ProfileField.find_by(key: key) || refuse!("no profile field keyed #{key}")
            end

            def access_request!(id)
              held = id.to_s[/\A\d+\z/] && Masks::Server::AccessRequest.open.find_by(id: id)

              managed!(held.actor) && held if held
              held || refuse!("no access request with that id is waiting")
            end

            def invited!(actor)
              actor_created!(actor, invited: true)

              Masks::Server::Invitations.open(actor: actor, journey: Masks::Server::Journey.manage(viewer))
            end

            def actor_created!(actor, invited:)
              audit!(Masks::Server::Event::ACTOR_CREATED, actor: actor, nickname: actor.nickname,
                                                          scopes: actor.scope_list, invited: invited)
            end

            def event_stream!(key)
              Masks::Server::EventStream.find_by(key: key) || refuse!("no event stream keyed #{key}")
            end

            def organization_named(key)
              return nil if key.blank?

              Masks::Server::Organization.find_by(key: key) || refuse!("no organization keyed #{key}")
            end

            def algorithm!(algorithm, offered = Masks::Server::SigningKey::ALGORITHMS)
              return algorithm if offered.include?(algorithm)

              refuse!("a signing algorithm is #{offered.to_sentence(two_words_connector: ' or ', last_word_connector: ', or ')}")
            end

            def signing_key!(kid)
              Masks::Server::SigningKey.find_by(kid: kid) || refuse!("no signing key with that kid")
            end

            def save!(record)
              refuse!(record.errors.full_messages.join("; ")) unless record.save

              record
            end
        end
      end
    end
  end
end
