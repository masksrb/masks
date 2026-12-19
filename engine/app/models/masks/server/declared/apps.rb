module Masks
  module Server
    class Declared
      module Apps
        DIGEST = /\A\h{64}\z/
        SIGNED_IN_BY_CODE = %w[authorization_code refresh_token].freeze

        private

          def apply_app(key, given)
            where = "app #{key}"
            known!(given, Keys::APP, where)

            client = Client.find_or_initialize_by(client_id: (given["client_id"] || key).to_s)
            raise Invalid, "#{where} is the manage console, and masks keeps that app itself" if client.client_id == Client::CONSOLE_ID

            created = client.new_record?
            preset = given["preset"] && (AppPreset.find(given["preset"]) || raise(Invalid, "#{where} names no preset called #{given['preset']}"))

            start_over(client, Keys::APP_SETTINGS)
            client.assign_attributes(described(preset, key, given).merge(dynamic: false, approved_at: client.approved_at || Time.current))
            configure_client(where, client, given.slice(*Keys::APP_SETTINGS))
            client.manage_roles = Scopes.join(given["manage_roles"]).presence if given.key?("manage_roles") || source.whole?
            client.sign_in_policy = named_policy(given["sign_in_policy"], where) if given.key?("sign_in_policy") || source.whole?
            revive(client)

            secret = secret_for(client, given, where)
            changed = client.changed?
            client.save!

            if created || changed
              Event.record!(created ? Event::CLIENT_CREATED : Event::CLIENT_UPDATED, client: client, by: Current.actor, name: client.name, declared: true)
            end

            tell("#{client.name} has the client secret #{secret}. It is not shown again.", preview: "#{client.name} gets a new client secret.") if secret
          rescue ActiveRecord::RecordInvalid, AppPreset::Unusable, ImportedHash::Malformed => e
            raise Invalid, "#{where}: #{e.message}"
          end

          def configure_client(where, client, settings)
            return if settings.empty?

            if settings.key?("token_endpoint_auth_method") && client.persisted? &&
               ((client.attribute_in_database(:token_endpoint_auth_method) == "none") != (settings["token_endpoint_auth_method"] == "none"))
              raise Invalid, "#{where}: a public client stays public, and a confidential one stays confidential"
            end

            settings["consent_lifetime"] = settings["consent_lifetime"].to_i.nonzero? if settings.key?("consent_lifetime")
            settings["required_scopes"] = Scopes.join(settings["required_scopes"]) if settings.key?("required_scopes")

            client.assign_attributes(settings)
            client.response_types = client.default_response_types if settings.key?("grant_types")
          end

          def described(preset, key, given)
            url = given["url"].to_s.strip.delete_suffix("/").presence

            held = {
              name: given["name"] || preset&.name || key,
              client_uri: url,
              redirect_uris: given["redirect_uris"] || (preset ? preset.redirect_uris(base: url, name: given["slug"]) : []),
              allowed_scopes: Scopes.join(given["scopes"] || preset&.scopes || %w[openid profile email]),
              allowed_groups: Array(given["allowed_groups"]),
              access_token_lifetime: given["access_token_lifetime"],
              refresh_token_lifetime: given["refresh_token_lifetime"],
              refresh_token_absolute_lifetime: given["refresh_token_absolute_lifetime"],
              consent_required: false
            }

            protocol = given["protocol"].presence || (Client::FORWARD if preset&.forward?)

            if protocol && protocol != Client::OIDC
              return held.merge(protocol: protocol, grant_types: [], response_types: [], token_endpoint_auth_method: "none")
            end

            held.merge(protocol: Client::OIDC, grant_types: SIGNED_IN_BY_CODE,
                       response_types: Client.response_types_for(%w[authorization_code]),
                       token_endpoint_auth_method: Client::DEFAULT_AUTH_METHOD)
          end

          def secret_for(client, given, where)
            unless client.secret?
              client.assign_attributes(secret_digest: nil, secret_check: nil)
              return nil
            end

            if (digest = given["client_secret_digest"]).present?
              keep_digest(client, digest.to_s, where)
              return nil
            end

            values = source.resolve(given.slice("client_secret", "client_secret_env"), where, held: client.secret_digest.present? ? %w[client_secret] : [])
            value = values["client_secret"].presence

            if value && value != Source::UNFILLED
              client.secret!(value.to_s) unless client.authenticate_secret(value.to_s)
              return nil
            end

            client.issue_secret! if client.secret_digest.blank?
          end

          def keep_digest(client, digest, where)
            raise Invalid, "#{where}: client_secret_digest is not a bcrypt digest" unless digest.match?(ImportedHash::BCRYPT_PATTERN)
            return if client.secret_digest == digest

            ImportedHash.new(digest).bounded!
            client.assign_attributes(secret_digest: digest, secret_check: nil)
          end

          def apply_ldap_credential(label, given)
            where = "LDAP credential #{label}"
            known!(given, Keys::LDAP_CREDENTIAL, where)

            held = LdapCredential.named(label)
            digest = credential_digest(given, where, held: held.present?)
            return if digest == Source::UNFILLED

            if held
              keep_password(held, digest, where) if digest && held.digest != digest
            else
              issue_credential(label, named_app(given["app"], where), digest, where)
            end
          rescue LdapCredential::Refused => e
            raise Invalid, "#{where}: #{e.message}"
          end

          def named_app(client_id, where)
            return nil if client_id.blank?

            Client.find_by(client_id: client_id.to_s) || raise(Invalid, "#{where} names the app #{client_id}, which masks does not know")
          end

          def issue_credential(label, client, digest, where)
            held = LdapCredential.issue!(label: label, by: Current.actor, client: client)

            if digest.nil?
              tell("the LDAP credential #{held.label} has the password #{held.secret}. It is not shown again.",
                   preview: "the LDAP credential #{held.label} gets a new password.")
            elsif !keep_password(held, digest, where)
              return held.delete
            end

            Event.record!(Event::LDAP_CREDENTIAL_ISSUED, by: Current.actor, client: client, label: held.label, declared: true)
          end

          def keep_password(held, digest, where)
            LdapCredential.transaction(requires_new: true) { held.update!(digest: digest) }
          rescue ActiveRecord::RecordNotUnique
            raise Invalid, "#{where}: another credential already uses that password. Use a new one" unless source.whole?

            source.lack("password", where)
            false
          end

          def credential_digest(given, where, held:)
            if (digest = given["secret_digest"]).present?
              raise Invalid, "#{where}: secret_digest is not a SHA-256 digest" unless digest.to_s.match?(DIGEST)

              return digest.to_s.downcase
            end

            secret = source.resolve(given.slice("secret", "secret_env"), where, held: held ? %w[secret] : [])["secret"].presence
            return secret if secret.nil? || secret == Source::UNFILLED

            Digest::SHA256.hexdigest(long_enough!(secret, where).to_s)
          end
      end
    end
  end
end
