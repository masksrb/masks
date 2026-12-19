module Masks
  module Server
    class Declared
      module Messages
        SHORTEST_SECRET = 20

        private

          def apply_mail_template(kind, given)
            known!(given, Keys::MAIL_TEMPLATE, "mail template #{kind}")
            raise Invalid, "no email is called #{kind}" unless MailTemplate::KINDS.key?(kind)

            template = MailTemplate.for(kind) || MailTemplate.new(kind: kind)
            naming("mail template #{kind}") { template.update!(subject: given["subject"], message: given["message"]) }
          end

          def apply_sender(key, given)
            known!(given, Keys::SENDER, "sender #{key}")

            klass = Sender.service_for(given["service"]) || raise(Invalid, "sender #{key}: there is no sender for #{given['service']}")
            sender = Sender.find_by(key: key) || klass.new(key: key)
            raise Invalid, "sender #{key} is #{sender.service}, and a sender keeps its service" unless sender.is_a?(klass)

            sender.name = given["name"] if given.key?("name")
            sender.name ||= key.humanize
            sender.settings = {} if source.whole?
            sender.configure(source.resolve(given["config"], "sender #{key}", held: sender.secrets_held))
            sender.primary = given.key?("primary") ? given["primary"] : (sender.primary || Sender.primary(klass.kind).nil?)
            revive(sender)

            naming("sender #{key}") { sender.save! }
          end

          def apply_event_stream(key, given)
            known!(given, Keys::EVENT_STREAM, "event stream #{key}")
            where = "event stream #{key}"

            stream = EventStream.find_or_initialize_by(key: key)
            created = stream.new_record?
            values = source.resolve(given, where, held: created ? [] : %w[secret])
            values.delete("secret") if values["secret"] == Source::UNFILLED

            start_over(stream, %w[actions organization_id])
            stream.assign_attributes(values.slice("name", "url", "actions"))
            stream.name ||= key.humanize
            stream.organization = named_organization(given["organization"], where) if given.key?("organization")
            stream.secret = long_enough!(values["secret"], where) if values["secret"].present? && values["secret"] != stream.secret
            revive(stream)

            changed = stream.changed - %w[key secret]
            naming(where) { stream.save! }

            if created
              Event.record!(Event::STREAM_CREATED, by: Current.actor, stream: key, declared: true)
              tell("#{stream.name} signs its events with the secret #{stream.secret}. It is not shown again.",
                   preview: "#{stream.name} gets a new signing secret.") if values["secret"].blank?
            elsif changed.any?
              Event.record!(Event::STREAM_UPDATED, by: Current.actor, stream: key, changed: changed, declared: true)
            end
          end

          def long_enough!(secret, where)
            return secret if secret.to_s.length >= SHORTEST_SECRET

            raise Invalid, "#{where}: a secret has at least #{SHORTEST_SECRET} characters"
          end
      end
    end
  end
end
