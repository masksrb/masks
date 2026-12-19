module Masks
  module Server
    require "test_helper"

    class ManageRolesTest < ActionDispatch::IntegrationTest
      ROLES = Scopes.join(ManageRoles::SCOPES)

      setup do
        host! host_for(@tenant)

        @owner = create_actor(@tenant, nickname: "owner", scopes: "openid profile email masks:manage")
        @client = create_client(
          @tenant,
          allowed_scopes: "openid profile email #{ROLES}",
          approved_at: Time.current,
          grant_types: [ "authorization_code", "refresh_token" ]
        )
      end

      def manager(role, nickname: role.split(":").last)
        create_actor(@tenant, nickname: nickname, scopes: "openid profile email #{role}")
      end

      def bearer_for(actor, scope: "openid #{ROLES}")
        reset!
        host! host_for(@tenant)
        sign_in_as(actor)
        authorize(client_id: @client.client_id, scope: scope, resource: issuer_for(@tenant).manage_resource)
        consent! if awaiting_consent?

        token(grant_type: "authorization_code", code: code_from, redirect_uri: OidcFlow::REDIRECT_URI,
              code_verifier: verifier, client_id: @client.client_id)["access_token"]
      end

      def ask(query, token, **variables)
        post "/manage/graphql",
             params: { query: query, variables: variables }.to_json,
             headers: { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "Bearer #{token}" }

        JSON.parse(response.body)
      end

      def refusal(body)
        body["errors"]&.first&.dig("message")
      end

      test "a reader reads everything and changes nothing" do
        held = bearer_for(manager(ManageRoles::READ))

        assert_equal [ "read" ], ask("{ manageLevels }", held).dig("data", "manageLevels")
        assert ask("{ actors { uuid } tenant { name } }", held).dig("data", "actors").any?

        body = ask(%(mutation { updateTenant(input: { name: "Mine" }) { tenant { name } } }), held)

        assert_match "needs masks:manage", refusal(body)
        refute_equal "Mine", @tenant.reload.name
      end

      test "a token only carries the roles the person holds, whatever the console asks for" do
        held = bearer_for(manager(ManageRoles::SUPPORT))

        assert_equal %w[read support], ask("{ manageLevels }", held).dig("data", "manageLevels")
        assert_equal [ Scopes::OPENID, ManageRoles::SUPPORT ].sort, Scopes.list(claims_in(held)["scope"]).sort
      end

      test "support helps a person with their account and cannot touch keys or policies" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid")
        held = bearer_for(manager(ManageRoles::SUPPORT))

        body = ask(%(mutation($uuid: ID!) { signOutActor(uuid: $uuid) { actor { uuid } } }), held, uuid: person.uuid)

        assert_nil body["errors"], body

        body = ask(%(mutation { rotateSigningKey { signingKey { kid } } }), held)

        assert_match "needs masks:manage or masks:manage:security", refusal(body)
      end

      test "support cannot do what would hand them someone else's account" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid", email: "person@example.com")
        enable_otp(person)
        held = bearer_for(manager(ManageRoles::SUPPORT))

        body = ask(%(mutation($uuid: ID!) { updateActor(uuid: $uuid, email: "mine@example.com") { actor { email } } }),
                   held, uuid: person.uuid)
        assert_match "changing someone's email address needs", refusal(body)

        body = ask(%(mutation($uuid: ID!) { generateBackupCodes(uuid: $uuid) { codes } }), held, uuid: person.uuid)
        assert_match "backup codes needs", refusal(body)

        body = ask(%(mutation($uuid: ID!) { resetPassword(uuid: $uuid) { url } }), held, uuid: person.uuid)
        assert_match "reset link masks cannot mail needs", refusal(body)

        body = ask(%(mutation($uuid: ID!) { verifyEmail(uuid: $uuid) { url } }), held, uuid: person.uuid)
        assert_match "link masks cannot mail needs", refusal(body)

        body = ask(%(mutation { createActor(email: "new@example.com", password: "a-long-password") { url } }), held)
        assert_match "link masks cannot mail needs", refusal(body)

        body = ask(%(mutation { inviteActors(emails: ["invited@example.com"]) { outcomes { url } } }), held)
        assert_match "link masks cannot mail needs", refusal(body)
        refute within { Actor.exists?(email: "invited@example.com") }

        assert_equal "person@example.com", within { person.reload.email }
      end

      test "support still sends a reset to the person's own inbox" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid", email: "person@example.com")
        held = bearer_for(manager(ManageRoles::SUPPORT))

        with_mailer do
          body = ask(%(mutation($uuid: ID!) { resetPassword(uuid: $uuid) { delivered url } }), held, uuid: person.uuid)

          assert_nil body["errors"], body
          assert body.dig("data", "resetPassword", "delivered")
          assert_nil body.dig("data", "resetPassword", "url")
        end
      end

      test "an owner can still change someone's email address" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid", email: "person@example.com")
        held = bearer_for(@owner)

        body = ask(%(mutation($uuid: ID!) { updateActor(uuid: $uuid, email: "new@example.com") { actor { email } } }),
                   held, uuid: person.uuid)

        assert_nil body["errors"], body
      end

      test "support invites many people at once, and each address says what happened" do
        create_actor(@tenant, nickname: "known", scopes: "openid", email: "known@example.com")
        held = bearer_for(manager(ManageRoles::SUPPORT))

        body = with_mailer do
          ask(%(mutation($emails: [String!]!) { inviteActors(emails: $emails) { outcomes { email outcome delivered } } }),
              held, emails: [ "New@Example.com", "known@example.com", "not an address", "", "new@example.com" ])
        end

        outcomes = body.dig("data", "inviteActors", "outcomes").to_h { |one| [ one["email"], one["outcome"] ] }

        assert_equal({ "new@example.com" => "invited", "known@example.com" => "exists", "not an address" => "invalid" }, outcomes)
        assert within { Actor.exists?(email: "new@example.com", activated_at: nil) }
      end

      test "putting the invited in groups takes the security role as well" do
        within { Group.create!(key: "family", name: "Family") }
        held = bearer_for(manager(ManageRoles::SUPPORT))

        body = ask(%(mutation { inviteActors(emails: ["kid@example.com"], groups: ["family"]) { outcomes { outcome } } }), held)

        assert_match "putting people in groups needs", refusal(body)
        refute within { Actor.exists?(email: "kid@example.com") }
      end

      test "security changes keys and policies and cannot touch people" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid")
        held = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { createSignInPolicy(key: "strict", name: "Strict") { signInPolicy { key } } }), held)

        assert_nil body["errors"], body

        body = ask(%(mutation($uuid: ID!) { signOutActor(uuid: $uuid) { actor { uuid } } }), held, uuid: person.uuid)

        assert_match "needs masks:manage or masks:manage:support", refusal(body)
      end

      test "support cannot change another manager, so it cannot take over an owner" do
        held = bearer_for(manager(ManageRoles::SUPPORT))

        body = ask(%(mutation($uuid: ID!) { updateActor(uuid: $uuid, email: "mine@example.com") { actor { uuid } } }),
                   held, uuid: @owner.uuid)

        assert_equal "only an owner can change another manager", refusal(body)
        refute_equal "mine@example.com", within { @owner.reload.email }

        session = within { Session.start!(actor: @owner) }

        body = ask(%(mutation($id: ID!) { revokeSession(id: $id) { session { id } } }), held, id: session.id.to_s)

        assert_equal "only an owner can change another manager", refusal(body)
      end

      test "only an owner hands out a manage role, to a person or to a client" do
        security = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { createClient(name: "Sly", allowedScopes: ["masks:manage"]) { client { clientId } } }), security)

        assert_match "only an owner can hand out masks:manage", refusal(body)

        support = bearer_for(manager(ManageRoles::SUPPORT, nickname: "helper"))

        body = ask(%(mutation { createActor(nickname: "new", scopes: ["openid", "masks:manage:read"]) { actor { uuid } } }), support)

        assert_match "only an owner can hand out masks:manage:read", refusal(body)

        body = ask(%(mutation($uuid: ID!, $scopes: [String!]!) { setActorScopes(uuid: $uuid, scopes: $scopes) { actor { uuid } } }),
                   support, uuid: create_actor(@tenant, nickname: "plain", scopes: "openid").uuid, scopes: [ "masks:manage" ])

        assert_match "needs masks:manage", refusal(body)
      end

      test "a scope ending in a colon is every manage scope it covers, so only an owner hands it out" do
        security = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { createClient(name: "Sly", allowedScopes: ["masks:"]) { client { clientId } } }), security)

        assert_match "only an owner can hand out masks:", refusal(body)

        support = bearer_for(manager(ManageRoles::SUPPORT, nickname: "helper"))

        body = ask(%(mutation { createActor(nickname: "new", scopes: ["openid", "masks:manage:"]) { actor { uuid } } }), support)

        assert_match "only an owner can hand out masks:manage:", refusal(body)

        sneaky = create_client(@tenant, name: "Sneaky", allowed_scopes: "openid masks:")

        body = ask(%(mutation($id: ID!) { updateClient(clientId: $id, name: "Mine") { client { name } } }), security, id: sneaky.client_id)

        assert_equal "only an owner can change a client that can carry a manage or provisioning scope", refusal(body)
      end

      test "security cannot repoint a client that can carry a manage scope" do
        held = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation($id: ID!) { updateClient(clientId: $id, name: "Mine") { client { name } } }), held, id: @client.client_id)

        assert_equal "only an owner can change a client that can carry a manage or provisioning scope", refusal(body)
      end

      test "an owner does everything" do
        held = bearer_for(@owner)

        assert_equal %w[read support security owner], ask("{ manageLevels }", held).dig("data", "manageLevels")

        body = ask(%(mutation { updateTenant(input: { name: "Renamed" }) { tenant { name } } }), held)

        assert_equal "Renamed", body.dig("data", "updateTenant", "tenant", "name")
      end

      test "a role taken away stops working on the next request" do
        reader = manager(ManageRoles::READ)
        held = bearer_for(reader)

        within { reader.update!(scopes: "openid profile email") }

        ask("{ viewer { uuid } }", held)

        assert_response :unauthorized
      end

      test "support sends an invitation again, and a reader cannot" do
        person = create_actor(@tenant, nickname: "person", email: "person@example.com")
        membership = within do
          Organization.create!(key: "acme", name: "Acme").memberships.create!(actor: person, role: "member", pending: true)
        end
        within { membership.update_columns(invited_at: 2.hours.ago) }

        reader = bearer_for(manager(ManageRoles::READ))
        body = ask(%(mutation($uuid: ID!) { resendOrganizationInvitation(organization: "acme", uuid: $uuid) { membership { expired } } }), reader, uuid: person.uuid)

        assert_match "needs masks:manage or masks:manage:support", refusal(body)

        support = bearer_for(manager(ManageRoles::SUPPORT, nickname: "helper"))
        body = ask(%(mutation($uuid: ID!) { resendOrganizationInvitation(organization: "acme", uuid: $uuid) { membership { expired expiresAt } } }), support, uuid: person.uuid)

        assert_nil body["errors"]
        refute body.dig("data", "resendOrganizationInvitation", "membership", "expired")
        assert_in_delta Membership.lifetime(@tenant).from_now, Time.zone.parse(body.dig("data", "resendOrganizationInvitation", "membership", "expiresAt")), 5
      end

      test "security creates an organization, and support fills it with people" do
        security = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { createOrganization(key: "acme", name: "Acme", roles: ["billing"]) { organization { roles members { role pending actor { identifier } } } } }), security)

        assert_equal %w[owner member billing], body.dig("data", "createOrganization", "organization", "roles")
        assert_equal [ { "role" => "owner", "pending" => false, "actor" => { "identifier" => "security" } } ],
                     body.dig("data", "createOrganization", "organization", "members")

        support = bearer_for(manager(ManageRoles::SUPPORT, nickname: "helper"))

        body = ask(%(mutation { createOrganization(key: "globex", name: "Globex") { organization { key } } }), support)

        assert_match "needs masks:manage or masks:manage:security", refusal(body)

        body = ask(%(mutation { addMember(organization: "acme", email: "new@acme.example", role: "owner") { membership { pending role actor { email activated } } } }), support)

        assert body.dig("data", "addMember", "membership", "pending"), body
        assert_equal "owner", body.dig("data", "addMember", "membership", "role")
        refute body.dig("data", "addMember", "membership", "actor", "activated")

        body = ask(%(mutation { addMember(organization: "acme", email: "owner@example.invalid", role: "member") { membership { pending } } }), support)

        assert_equal "only an owner can change another manager", refusal(body)
      end

      test "the last owner of an organization cannot be removed or demoted" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid")
        within { Organization.create!(key: "acme", name: "Acme").memberships.create!(actor: person, role: "owner") }

        held = bearer_for(manager(ManageRoles::SUPPORT))

        body = ask(%(mutation($uuid: ID!) { removeMember(organization: "acme", uuid: $uuid) { organization { key } } }), held, uuid: person.uuid)

        assert_equal "Acme needs an owner", refusal(body)

        body = ask(%(mutation($uuid: ID!) { setMemberRole(organization: "acme", uuid: $uuid, role: "member") { membership { role } } }), held, uuid: person.uuid)

        assert_match "needs an owner", refusal(body)
      end

      test "a role someone still holds stays in the organization" do
        person = create_actor(@tenant, nickname: "person", scopes: "openid")
        within { Organization.create!(key: "acme", name: "Acme", roles: [ "billing" ]).memberships.create!(actor: person, role: "billing") }

        held = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { updateOrganization(key: "acme", roles: []) { organization { roles } } }), held)

        assert_equal "members still hold billing", refusal(body)
        assert_equal [ "billing" ], within { Organization.find_by!(key: "acme").roles }
      end

      test "security gives an organization its own sign-in policy and a provisioning token" do
        within do
          Organization.create!(key: "acme", name: "Acme")
          SignInPolicy.create!(key: "strict", name: "Strict", second_factor_required: true)
        end

        held = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { updateOrganization(key: "acme", signInPolicy: "strict") { organization { signInPolicy { key } } } }), held)

        assert_equal "strict", body.dig("data", "updateOrganization", "organization", "signInPolicy", "key")

        body = ask(%(mutation { issueProvisioningToken(label: "Acme Entra", organization: "acme") { secret provisioningToken { organization { key } } } }), held)

        assert_equal "acme", body.dig("data", "issueProvisioningToken", "provisioningToken", "organization", "key")

        body = ask(%(mutation { updateOrganization(key: "acme", signInPolicy: "") { organization { signInPolicy { key } } } }), held)

        assert_nil body.dig("data", "updateOrganization", "organization", "signInPolicy")
      end

      def export(held, from: 1.day.ago, to: 1.minute.from_now, **filters)
        ask(%(mutation($from: ISO8601DateTime!, $to: ISO8601DateTime!, $action: String) {
              exportEvents(from: $from, to: $to, action: $action) { url count }
            }), held, from: from.iso8601, to: to.iso8601, **filters)
      end

      test "a reader exports a range of events and downloads it in the browser they asked from" do
        reader = manager(ManageRoles::READ)
        held = bearer_for(reader)
        within { Event.record!(Event::TENANT_UPDATED, actor: @owner, name: "x") }

        body = export(held, action: Event::TENANT_UPDATED)
        url = body.dig("data", "exportEvents", "url")

        assert_equal 1, body.dig("data", "exportEvents", "count")

        get URI.parse(url).path

        assert_response :success
        assert_equal "application/x-ndjson", response.media_type
        assert_equal "no-store", response.headers["Cache-Control"]

        lines = response.body.lines.map { |line| JSON.parse(line) }

        assert_equal [ Event::TENANT_UPDATED ], lines.map { |line| line["action"] }
        assert_equal @owner.uuid, lines.first["actor"]
        assert within { Event.where(action: Event::EVENTS_EXPORTED, by: reader).exists? }
      end

      test "an export link is useless without the manager's own session, and useless once altered" do
        held = bearer_for(manager(ManageRoles::READ))
        path = URI.parse(export(held).dig("data", "exportEvents", "url")).path

        get "#{path}x"
        assert_response :not_found

        bearer_for(@owner)
        get path
        assert_response :forbidden

        reset!
        host! host_for(@tenant)
        get path
        assert_response :forbidden
      end

      test "an export link stops working after ten minutes" do
        held = bearer_for(manager(ManageRoles::READ))
        path = URI.parse(export(held).dig("data", "exportEvents", "url")).path

        travel(EventExport::LIFETIME + 1.second) { get path }

        assert_response :not_found
      end

      test "an export of more than 250,000 events is refused" do
        assert_equal 250_000, EventExport::CEILING

        export = EventExport.new(from: 1.day.ago, to: Time.current, by: "someone")
        export.define_singleton_method(:scope) { Struct.new(:count).new(250_001) }

        assert_match "more than 250000 events", assert_raises(EventExport::Refused) { export.validate! }.message
      end

      test "events are kept 180 days by default, and from 30 days to seven years when an owner sets it" do
        assert_equal 180.days, @tenant.event_retention

        { 29 => false, 30 => true, 2555 => true, 2556 => false }.each do |days, accepted|
          @tenant.event_retention_days = days

          assert_equal accepted, @tenant.valid?, "#{days} days"
        end
      end

      test "an export covers at most a year" do
        body = export(bearer_for(@owner), from: 400.days.ago)

        assert_match "at most 366 days", refusal(body)
      end

      test "the owner sets how long each emailed link lasts, and zero goes back to the default" do
        fields = "invitationLifetime organizationInvitationLifetime passwordResetLifetime emailVerificationLifetime"
        body = ask(%(mutation { updateTenant(input: { invitationLifetime: 86400, organizationInvitationLifetime: 259200,
                                             passwordResetLifetime: 900, emailVerificationLifetime: 3600 }) { tenant { #{fields} } } }),
                   bearer_for(@owner))

        assert_equal({ "invitationLifetime" => 86_400, "organizationInvitationLifetime" => 259_200,
                       "passwordResetLifetime" => 900, "emailVerificationLifetime" => 3600 },
                     body.dig("data", "updateTenant", "tenant"))
        assert_equal 15.minutes, PasswordReset.lifetime(@tenant.reload)

        body = ask(%(mutation { updateTenant(input: { passwordResetLifetime: 0 }) { tenant { passwordResetLifetime } } }), bearer_for(@owner))

        assert_equal 1800, body.dig("data", "updateTenant", "tenant", "passwordResetLifetime")
        assert_equal 30.minutes, PasswordReset.lifetime(@tenant.reload)
      end

      test "a link lifetime outside its bounds is refused" do
        held = bearer_for(@owner)

        body = ask(%(mutation { updateTenant(input: { passwordResetLifetime: 60 }) { tenant { passwordResetLifetime } } }), held)
        assert_match "Password reset lifetime must be from 5 minutes to 1 day", refusal(body)

        body = ask(%(mutation { updateTenant(input: { invitationLifetime: 3888000 }) { tenant { invitationLifetime } } }), held)
        assert_match "Invitation lifetime must be from 1 hour to 30 days", refusal(body)

        assert_equal 30.minutes.to_i, @tenant.reload.password_reset_lifetime
        assert_equal 7.days.to_i, @tenant.invitation_lifetime
      end

      test "only an owner changes link lifetimes" do
        body = ask(%(mutation { updateTenant(input: { passwordResetLifetime: 900 }) { tenant { passwordResetLifetime } } }),
                   bearer_for(manager(ManageRoles::READ)))

        assert_match "needs masks:manage", refusal(body)
        assert_equal 30.minutes.to_i, @tenant.reload.password_reset_lifetime
      end

      test "the owner sets how long events are kept, and the nightly sweep follows it" do
        body = ask(%(mutation { updateTenant(input: { eventRetentionDays: 30 }) { tenant { eventRetentionDays } } }), bearer_for(@owner))

        assert_equal 30, body.dig("data", "updateTenant", "tenant", "eventRetentionDays")

        within do
          old = travel_to(40.days.ago) { Event.record!(Event::TENANT_UPDATED, name: "old") }
          recent = travel_to(20.days.ago) { Event.record!(Event::TENANT_UPDATED, name: "recent") }

          CleanupJob.perform_now

          refute Event.exists?(old.id)
          assert Event.exists?(recent.id)
        end
      end

      test "only an owner issues a provisioning token for every account, or a client that provisions" do
        within { Organization.create!(key: "acme", name: "Acme") }
        held = bearer_for(manager(ManageRoles::SECURITY))

        body = ask(%(mutation { issueProvisioningToken(label: "everyone") { secret } }), held)

        assert_match "only an owner can issue a token for every account", refusal(body)

        body = ask(%(mutation { issueProvisioningToken(label: "acme", organization: "acme") { secret } }), held)

        assert body.dig("data", "issueProvisioningToken", "secret").present?

        body = ask(%(mutation { createClient(name: "Sync", allowedScopes: ["masks:scim"]) { client { clientId } } }), held)

        assert_match "only an owner can hand out masks:scim", refusal(body)
      end

      test "each role reaches the mutations the security guide gives it" do
        guide = {
          support: %w[createActor inviteActors approveActor updateActor signOutActor suspendActor restoreActor resetPassword
                      resetSecondFactors blockDevice unblockDevice revokeSession revokeConsent revokeToken addMember setMemberRole removeMember],
          security: %w[stageSigningKey rotateSigningKey activateSigningKey discardSigningKey createClient updateClient rotateClientSecret
                       createSamlApplication createProvider updateProvider createSignInPolicy updateSignInPolicy createSender updateSender
                       createEventStream updateEventStream createOrganization updateOrganization createGroup updateGroup releaseNamespace
                       claimDomain releaseDomain createProfileField updateProfileField updateCaptcha grantAccess declineAccess blockDevices
                       issueProvisioningToken],
          owner: %w[updateTenant uploadTenantLogo updateMailTemplate issueLdapCredential revokeLdapCredential serveDomain deleteActor
                    setActorScopes]
        }

        guide.each do |level, names|
          names.each { |name| assert_equal level, ManageSchema.mutation.fields.fetch(name).resolver.level, name }
        end
      end

      test "a mutation that names no role needs masks:manage" do
        assert_equal :owner, Class.new(Manage::Mutations::BaseMutation).level
        assert_equal [ Scopes::MANAGE ], ManageRoles::LEVELS.fetch(:owner)
      end

      test "every mutation in the schema declares the least role it needs" do
        undeclared = ManageSchema.mutation.fields.values.reject { |field| field.resolver.level_declared }

        assert_empty undeclared.map(&:name)
      end
    end
  end
end
