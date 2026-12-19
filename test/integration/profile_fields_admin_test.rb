module Masks
  module Server
    require "test_helper"

    class ProfileFieldsAdminTest < ActionDispatch::IntegrationTest
      KEY = "ssh-ed25519 #{Base64.strict_encode64([ 11 ].pack('N') + 'ssh-ed25519' + [ 32 ].pack('N') + ('k' * 32))}".freeze

      setup do
        host! host_for(@tenant)
        @manager = create_actor(nickname: "manager", scopes: "openid masks:manage")
        @ada = create_actor(nickname: "ada")
        @console = create_client(@tenant, allowed_scopes: "openid masks:manage masks:manage:support", approved_at: Time.current)
      end

      def ask(query, bearer: @bearer ||= manage_bearer(@manager, @console), **variables)
        manage(query, bearer: bearer, **variables)
      end

      def filled
        within { @ada.reload }
      end

      test "a manager makes a field, fills it, and chooses which client gets it" do
        made = ask(%(mutation { createProfileField(key: "department", name: "Department") { profileField { key selfService multiple } } }))
        assert_equal({ "key" => "department", "selfService" => false, "multiple" => false }, made.dig("data", "createProfileField", "profileField"), made.to_s)

        ask("mutation($u: ID!, $v: JSON) { updateActor(uuid: $u, profileValues: $v) { actor { profileValues } } }",
            u: @ada.uuid, v: { department: "Research" })
        assert_equal({ "department" => "Research" }, filled.profile_values)

        client = create_client(@tenant)
        set = "mutation($c: ID!, $r: JSON) { updateClient(clientId: $c, releasedFields: $r) { client { releasedFields } } }"
        assert_equal({ "dept" => "department" }, ask(set, c: client.client_id, r: { dept: "department" }).dig("data", "updateClient", "client", "releasedFields"))
        assert ask(set, c: client.client_id, r: { sub: "department" })["errors"].present?

        ask(%(mutation { deleteProfileField(key: "department") { key } }))
        assert_empty filled.profile_values
        assert_equal %w[profile_field.created profile_field.deleted], within { Event.where("action LIKE 'profile_field.%'").order(:id).pluck(:action) }
      end

      test "someone who only supports people changes neither fields nor Linux ids" do
        within { ProfileField.create!(key: "department", name: "Department") }
        helper = create_actor(nickname: "helper", scopes: "openid masks:manage:support", email: "helper@example.invalid", otp: true)
        sign_in_as(helper)
        authorize(client_id: @console.client_id, scope: "openid masks:manage:support", resource: issuer_for(@tenant).manage_resource)
        consent! if awaiting_consent?
        bearer = token(grant_type: "authorization_code", code: code_from, redirect_uri: OidcFlow::REDIRECT_URI,
                       code_verifier: verifier, client_id: @console.client_id)["access_token"]

        [ [ "$v: JSON", "profileValues: $v", { department: "Board" } ], [ "$v: Int", "uidNumber: $v", 1001 ],
          [ "$v: String", "homeDirectory: $v", "/root" ] ].each do |type, argument, value|
          body = ask("mutation($u: ID!, #{type}) { updateActor(uuid: $u, #{argument}) { actor { uuid } } }", bearer: bearer, u: @ada.uuid, v: value)
          assert body["errors"].present?, argument
        end

        body = ask("mutation($u: ID!) { updateActor(uuid: $u, name: \"Ada\") { actor { name } } }", bearer: bearer, u: @ada.uuid)
        assert_equal "Ada", body.dig("data", "updateActor", "actor", "name"), body.to_s
        assert_empty filled.profile_values
        assert_nil filled.uid_number
      end

      test "turning on Linux accounts gives everyone an id, and a manager removes an SSH key" do
        ask("mutation { updateTenant(input: { ldapEnabled: true, ldapPosix: true }) { tenant { ldapPosix } } }")
        key = within { SshKey.add!(actor: @ada, text: KEY) }
        body = ask("query($u: ID!) { actor(uuid: $u) { posix uidNumber gidNumber sshKeys { id fingerprint } } }", u: @ada.uuid)

        assert body.dig("data", "actor", "posix"), body.to_s
        assert_equal key.fingerprint, body.dig("data", "actor", "sshKeys", 0, "fingerprint")

        ask("mutation($u: ID!, $i: ID!) { removeSshKey(uuid: $u, id: $i) { actor { uuid } } }", u: @ada.uuid, i: key.id.to_s)
        assert_empty within { SshKey.all.to_a }
        assert_equal @ada.id, within { Event.find_by!(action: Event::SSH_KEY_REMOVED).actor_id }
      end
    end
  end
end
