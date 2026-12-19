module Masks
  module Server
    require "test_helper"
    require_relative "../support/dpop"

    class MachineManageTest < ActionDispatch::IntegrationTest
      include DpopProofs

      GRANT = Client::CLIENT_CREDENTIALS

      setup do
        host! host_for(@tenant)

        @owner = create_actor(@tenant, nickname: "owner", scopes: "openid masks:manage")
        @console = create_client(
          @tenant, name: "Console", allowed_scopes: "openid #{Scopes.join(ManageRoles::SCOPES)}",
                   approved_at: Time.current, grant_types: [ "authorization_code" ]
        )
      end

      def machine(role = nil, **attributes)
        within do
          client = Client.new(
            client_id: SecureRandom.uuid, name: "Deploy", grant_types: [ GRANT ], response_types: [],
            allowed_scopes: "", manage_roles: role, approved_at: Time.current, dynamic: false, **attributes
          )
          client.issue_secret! unless client.public?
          client.save!
          client
        end
      end

      def grant(client, **params)
        token(grant_type: GRANT, client_id: client.client_id, client_secret: client.secret, **params)
      end

      def bearer(client, **params)
        grant(client, **params).fetch("access_token")
      end

      def ask(query, token, scheme: "Bearer", headers: {}, **variables)
        post "/manage/graphql",
             params: { query: query, variables: variables }.to_json,
             headers: { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "#{scheme} #{token}" }.merge(headers)

        JSON.parse(response.body.presence || "{}")
      end

      def refusal(body)
        body["errors"]&.first&.dig("message")
      end

      def person_bearer(actor, scope: ManageRoles::OWNER)
        sign_in_as(actor)
        authorize(client_id: @console.client_id, scope: "openid #{scope}", resource: issuer_for(@tenant).manage_resource)
        consent! if awaiting_consent?

        token(grant_type: "authorization_code", code: code_from, redirect_uri: OidcFlow::REDIRECT_URI,
              code_verifier: verifier, client_id: @console.client_id)["access_token"]
      end

      def grant_role(token, client, *roles)
        ask("mutation($id: ID!, $roles: [String!]) { updateClient(clientId: $id, manageRoles: $roles) { client { manageRoles } } }",
            token, id: client.client_id, roles: roles)
      end

      test "an owner grants a machine a role, and the machine uses it" do
        client = machine

        body = grant_role(person_bearer(@owner), client, ManageRoles::READ)
        assert_equal [ ManageRoles::READ ], body.dig("data", "updateClient", "client", "manageRoles"), body

        issued = grant(client)
        claims = claims_in(issued["access_token"])

        assert_equal ManageRoles::READ, issued["scope"]
        assert_equal issuer_for(@tenant).manage_resource, claims["aud"]
        assert_equal client.client_id, claims["sub"]

        body = ask("{ viewer { uuid } viewerClient { clientId } manageLevels tenant { name } }", issued["access_token"])

        assert_nil body.dig("data", "viewer")
        assert_equal client.client_id, body.dig("data", "viewerClient", "clientId")
        assert_equal [ "read" ], body.dig("data", "manageLevels")
      end

      test "a machine passes the same role checks a person does" do
        body = ask(%(mutation { updateTenant(input: { name: "Mine" }) { tenant { name } } }), bearer(machine(ManageRoles::READ)))
        assert_match "needs masks:manage", refusal(body)

        held = bearer(machine(ManageRoles::SECURITY))
        assert_nil ask(%(mutation { createSignInPolicy(key: "strict", name: "Strict") { signInPolicy { key } } }), held)["errors"]

        body = ask("mutation($uuid: ID!) { signOutActor(uuid: $uuid) { actor { uuid } } }", held, uuid: @owner.uuid)
        assert_match "needs masks:manage or masks:manage:support", refusal(body)

        body = ask("mutation($uuid: ID!) { signOutActor(uuid: $uuid) { actor { uuid } } }", bearer(machine(ManageRoles::SUPPORT)), uuid: @owner.uuid)
        assert_equal "only an owner can change another manager", refusal(body)
      end

      test "the activity names the machine as the one who made each change" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid")
        client = machine(ManageRoles::OWNER)
        held = bearer(client)

        assert_nil ask(%(mutation { updateTenant(input: { name: "Renamed" }) { tenant { name } } }), held)["errors"]
        assert_nil ask("mutation($uuid: ID!) { suspendActor(uuid: $uuid) { actor { uuid } } }", held, uuid: person.uuid)["errors"]

        within do
          [ Event::TENANT_UPDATED, Event::ACTOR_SUSPENDED ].each do |action|
            event = Event.where(action: action).sole

            assert_equal client, event.by_client, action
            assert_nil event.by, action
            assert_equal client.client_id, event.exported[:by_client], action
          end
        end

        body = ask(%({ events(action: "tenant.updated") { by { uuid } byClient { clientId } } }), held)
        assert_equal [ { "by" => nil, "byClient" => { "clientId" => client.client_id } } ], body.dig("data", "events")
      end

      test "a person's change names the person and no machine" do
        ask(%(mutation { updateTenant(input: { name: "Renamed" }) { tenant { name } } }), person_bearer(@owner))

        event = within { Event.where(action: Event::TENANT_UPDATED).sole }
        assert_equal @owner.id, event.by_id
        assert_nil event.by_client_id
      end

      test "only an owner, a person or a machine, can grant a role" do
        other = machine(nil, name: "Other")
        security = create_actor(@tenant, nickname: "security", scopes: "openid #{ManageRoles::SECURITY}")

        [ person_bearer(security, scope: ManageRoles::SECURITY), bearer(machine(ManageRoles::SECURITY)) ].each do |held|
          [ ManageRoles::OWNER, ManageRoles::SECURITY, ManageRoles::READ ].each do |role|
            assert_match "only an owner can hand out #{role}", refusal(grant_role(held, other, role))
          end

          body = ask(%(mutation($roles: [String!]) { createClient(name: "Sly", manageRoles: $roles) { secret } }), held,
                     roles: [ ManageRoles::OWNER ])
          assert_match "only an owner can hand out", refusal(body)
        end

        assert_nil within { other.reload.manage_roles }
        assert_nil grant_role(bearer(machine(ManageRoles::OWNER)), other, ManageRoles::READ)["errors"]
      end

      test "a machine below owner cannot widen itself or reach the keys of a stronger one" do
        client = machine(ManageRoles::SECURITY)
        stronger = machine(ManageRoles::OWNER, name: "Stronger")
        held = bearer(client)

        assert_match "only an owner", refusal(grant_role(held, client, ManageRoles::OWNER))
        assert_equal ManageRoles::SECURITY, within { client.reload.manage_roles }

        body = ask("mutation($id: ID!) { rotateClientSecret(clientId: $id) { secret } }", held, id: stronger.client_id)
        assert_match "only an owner can change a client", refusal(body)
      end

      test "an owner machine cannot take the role away from itself" do
        client = machine(ManageRoles::OWNER)

        assert_match "cannot take masks:manage away from itself", refusal(grant_role(bearer(client), client, ManageRoles::READ))
        assert_equal ManageRoles::OWNER, within { client.reload.manage_roles }
      end

      test "a public, self-registered, enrolled, or unapproved client never holds a role" do
        app = create_client(@tenant, name: "App", approved_at: Time.current)

        [
          { token_endpoint_auth_method: "none", grant_types: [ "authorization_code" ] },
          { dynamic: true },
          { enrolled_by: app },
          { approved_at: nil, grant_types: [ "refresh_token" ] },
          { grant_types: [ "refresh_token" ] }
        ].each do |attributes|
          error = assert_raises(ActiveRecord::RecordInvalid, attributes.inspect) { machine(ManageRoles::READ, **attributes) }
          assert_match "may only be held by an approved client", error.message
        end

        assert_raises(ActiveRecord::RecordInvalid) { machine("masks:scim") }
      end

      test "a role written past the checks onto a self-registered client still opens nothing" do
        client = machine(ManageRoles::OWNER)
        held = bearer(client)
        within { client.update_columns(dynamic: true) }

        ask("{ manageLevels }", held)
        assert_response :unauthorized
        assert_equal "invalid_scope", grant(client, scope: ManageRoles::OWNER)["error"]
      end

      test "taking the role away stops a token already issued" do
        client = machine(ManageRoles::OWNER)
        held = bearer(client)
        assert_equal %w[read support security owner], ask("{ manageLevels }", held).dig("data", "manageLevels")

        within { client.update!(manage_roles: ManageRoles::READ) }
        ask("{ manageLevels }", held)
        assert_response :unauthorized

        within { client.update!(manage_roles: nil) }
        ask("{ manageLevels }", held)
        assert_response :unauthorized
        assert_match "no longer holds a manage role", response.headers["WWW-Authenticate"]
      end

      test "archiving the machine stops its token" do
        client = machine(ManageRoles::OWNER)
        held = bearer(client)
        within { client.update!(archived_at: Time.current) }

        ask("{ manageLevels }", held)
        assert_response :unauthorized
      end

      test "a manage scope a client may only ask for on behalf of a person gives a machine nothing" do
        client = machine(nil, allowed_scopes: "reports:read #{Scopes.join(ManageRoles::SCOPES)}")

        ManageRoles::SCOPES.each { |scope| assert_equal "invalid_scope", grant(client, scope: scope)["error"], scope }
        assert_equal "reports:read", grant(client)["scope"]
      end

      test "a manage token is for the manage API alone" do
        resource = "https://reports.example.com/api"
        client = machine(ManageRoles::OWNER, allowed_scopes: "reports:read", resources: [ resource ])

        plain = grant(client)
        assert_equal "reports:read", plain["scope"]
        assert_equal resource, claims_in(plain["access_token"])["aud"]

        assert_equal "invalid_target", grant(client, scope: ManageRoles::OWNER, resource: resource)["error"]
        assert_equal "invalid_scope", grant(client, scope: "reports:read #{ManageRoles::OWNER}")["error"]

        managing = grant(client, resource: issuer_for(@tenant).manage_resource)
        assert_equal ManageRoles::OWNER, managing["scope"]
      end

      test "a manage token held to a key needs the proof" do
        client = machine(ManageRoles::OWNER, dpop_bound_access_tokens: true)
        assert_equal "invalid_dpop_proof", grant(client)["error"]

        post "/token",
             params: { grant_type: GRANT, client_id: client.client_id, client_secret: client.secret },
             headers: with_dpop(method: "POST", url: "#{origin_for(@tenant)}/token")
        held = JSON.parse(response.body)["access_token"]

        ask("{ manageLevels }", held)
        assert_response :unauthorized

        ask("{ manageLevels }", held, scheme: "DPoP")
        assert_response :unauthorized

        proven = with_dpop(method: "POST", url: "#{origin_for(@tenant)}/manage/graphql", access_token: held)
        assert_includes ask("{ manageLevels }", held, scheme: "DPoP", headers: proven).dig("data", "manageLevels"), "owner"
      end

      test "an exchanged manage token opens nothing" do
        held = bearer(machine(ManageRoles::OWNER))
        other = machine(ManageRoles::OWNER, name: "Other", grant_types: [ GRANT, Exchange::GRANT_TYPE ],
                                            allowed_scopes: ManageRoles::OWNER)

        exchanged = token(
          grant_type: Exchange::GRANT_TYPE, subject_token: held, subject_token_type: Exchange::ACCESS_TOKEN,
          client_id: other.client_id, client_secret: other.secret
        )
        assert exchanged["access_token"], exchanged

        ask("{ manageLevels }", exchanged["access_token"])
        assert_response :unauthorized
      end

      test "what needs a person refuses a machine and says so" do
        held = bearer(machine(ManageRoles::OWNER))

        body = ask(%(mutation { createOrganization(key: "acme", name: "Acme") { organization { key } } }), held)
        assert_equal "createOrganization needs a person, and this token belongs to a client", refusal(body)
        refute within { Organization.exists?(key: "acme") }

        body = ask("mutation($from: ISO8601DateTime!, $to: ISO8601DateTime!) { exportEvents(from: $from, to: $to) { url } }", held,
                   from: 1.day.ago.iso8601, to: Time.current.iso8601)
        assert_equal "exportEvents needs a person, and this token belongs to a client", refusal(body)
      end

      test "a machine runs the mutations that name who did them" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid", email: "person@example.com")
        organization = within { Organization.create!(key: "acme", name: "Acme") }
        within { Group.create!(key: "family", name: "Family") }
        held = bearer(machine(ManageRoles::OWNER))

        {
          "addGroupMember" => %(addGroupMember(key: "family", uuid: "#{person.uuid}") { __typename }),
          "addMember" => %(addMember(organization: "#{organization.key}", role: "member", uuid: "#{person.uuid}") { __typename }),
          "createActor" => %(createActor(nickname: "fresh", email: "fresh@example.com") { __typename }),
          "inviteActors" => %(inviteActors(emails: ["invited@example.com"]) { __typename }),
          "resetPassword" => %(resetPassword(uuid: "#{person.uuid}") { __typename }),
          "verifyEmail" => %(verifyEmail(uuid: "#{person.uuid}") { __typename }),
          "setActorScopes" => %(setActorScopes(uuid: "#{person.uuid}", scopes: ["openid", "email"]) { __typename }),
          "issueProvisioningToken" => %(issueProvisioningToken(label: "sync") { __typename }),
          "issueLdapCredential" => %(issueLdapCredential(label: "nas") { __typename }),
          "createClient" => %(createClient(name: "Made") { __typename }),
          "signOutActor" => %(signOutActor(uuid: "#{person.uuid}") { __typename }),
          "deleteActor" => %(deleteActor(uuid: "#{person.uuid}") { __typename })
        }.each do |name, call|
          body = with_mailer { ask("mutation { #{call} }", held) }

          assert_nil body["errors"], "#{name}: #{body}"
        end
      end

      test "reconnecting an app by handshake drops a role its client held" do
        resource = "https://app.example.com/api"
        client = machine(ManageRoles::OWNER, resources: [ resource ])
        helper = create_actor(@tenant, nickname: "helper", scopes: "openid #{Scopes::HANDSHAKE}")
        handshake = Handshake.new(name: "App", redirect_uris: [ OidcFlow::REDIRECT_URI ], resource: resource,
                                  scopes: "openid", return_to: "https://app.example.com/back", state: "held",
                                  auth_method: "client_secret_basic", backchannel_logout_uri: nil,
                                  post_logout_redirect_uri: nil)

        within do
          assert_equal client, Client.approve!(handshake, actor: helper)
          assert_nil client.reload.manage_roles
        end
      end
    end
  end
end
