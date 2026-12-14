module Masks
  module Server
    require "test_helper"

    class ApiSignupTest < ActionDispatch::IntegrationTest
      include ActiveJob::TestHelper

      PASSWORD = "a-long-enough-password".freeze

      setup do
        host! host_for(@tenant)

        @owner = create_actor(@tenant, nickname: "owner", scopes: "openid masks:manage")
        policy!
        @client = signup_client
        ActionMailer::Base.deliveries.clear
      end

      def policy!(**attributes)
        within(@tenant) do
          SignInPolicy.create!({ key: "open", name: "Open", signup: true, second_factors: [ "backup_codes" ] }.merge(attributes))
        end.tap { |held| @tenant.update!(sign_in_policy: held) }
      end

      def signup_client(scopes: "openid profile email masks:signup", method: "client_secret_basic")
        client = create_client(token_endpoint_auth_method: method, allowed_scopes: scopes, approved_at: Time.current,
                               consent_required: false)

        within(@tenant) do
          secrets[client.client_id] = client.issue_secret! if client.secret?
          client.save!
        end

        client
      end

      def secrets
        @secrets ||= {}
      end

      def sign_up(client: @client, secret: secrets[client.client_id], **fields)
        perform_enqueued_jobs do
          post "/signup", params: { client_id: client.client_id, client_secret: secret, **fields }.compact
        end

        JSON.parse(response.body)
      end

      def refusals(body)
        body.fetch("refusals") { flunk body.inspect }.map { |held| [ held["field"], held["reason"] ] }
      end

      def actor(email = "ada@example.com")
        within(@tenant) { Actor.find_by!(email: email) }
      end

      def fresh_browser
        reset!
        host! host_for(@tenant)
      end

      test "a client holding masks:signup creates an account and the transfer token signs the browser in" do
        body = sign_up(email: "ada@example.com", nickname: "ada", name: "Ada", password: PASSWORD, sign_in: true)

        assert_response :created
        assert_equal "no-store", response.headers["Cache-Control"]
        assert_equal "active", body["status"]
        assert_equal "ada@example.com", body.dig("actor", "email")
        assert_equal "Ada", body.dig("actor", "name")
        assert_equal false, body.dig("actor", "email_verified")
        assert body["session_transfer_token"].present?
        assert_operator body["expires_in"], :<=, 60

        created = actor
        assert_equal created.uuid, body.dig("actor", "sub")
        assert created.signed_up_at.present?
        assert created.authenticate(PASSWORD)
        assert_equal Scopes::STANDARD.sort, created.scope_list
        within(@tenant) { assert Event.exists?(action: Event::ACCOUNT_CREATED, actor: created, client: @client) }

        fresh_browser
        authorize(client_id: @client.client_id, session_transfer_token: body["session_transfer_token"])

        assert_response :redirect, auth_data.inspect
        assert code_from.present?
        within(@tenant) do
          held = Session.where(actor: created).sole
          assert_equal [ "pwd" ], held.amr
          assert_equal "password", held.first_factor
        end
      end

      test "a signup starts no session of its own, and a transfer the browser cannot use is spent" do
        body = sign_up(email: "ada@example.com", password: PASSWORD, sign_in: true)
        created = actor

        assert_equal 0, within(@tenant) { Session.where(actor: created).count }

        sign_in_as(@owner)
        authorize(client_id: @client.client_id, session_transfer_token: body["session_transfer_token"])

        within(@tenant) do
          assert_equal 0, Session.where(actor: created).count
          assert_nil SessionTransfer.claim(body["session_transfer_token"])
        end
      end

      test "a policy confirming by code answers pending_confirmation and masks asks for the code after the handoff" do
        policy!(key: "code", confirmation: SignInPolicy::CODE)

        body = with_mailer { sign_up(email: "ada@example.com", password: PASSWORD, sign_in: true) }

        assert_response :created
        assert_equal "pending_confirmation", body["status"]
        assert_nil actor.email_verified_at
        assert_empty ActionMailer::Base.deliveries

        fresh_browser
        authorize(client_id: @client.client_id, session_transfer_token: body["session_transfer_token"])

        assert_equal "confirm-email", auth_data["prompt"]
      end

      test "a policy confirming by link answers pending_confirmation and sends the link" do
        policy!(key: "link", confirmation: SignInPolicy::LINK)

        body = with_mailer { sign_up(email: "ada@example.com", password: PASSWORD) }

        assert_response :created
        assert_equal "pending_confirmation", body["status"]
        within(@tenant) { assert EmailVerification.where(actor: actor).exists? }
        assert_equal [ "ada@example.com" ], ActionMailer::Base.deliveries.last.to
      end

      test "a policy confirming by approval answers pending_approval and holds the handoff" do
        policy!(key: "approval", confirmation: SignInPolicy::APPROVAL)

        body = sign_up(email: "ada@example.com", password: PASSWORD, sign_in: true)

        assert_response :created
        assert_equal "pending_approval", body["status"]
        assert actor.pending_approval_at.present?
        within(@tenant) { assert Event.exists?(action: Event::APPROVAL_REQUESTED, actor: actor) }

        fresh_browser
        authorize(client_id: @client.client_id, session_transfer_token: body["session_transfer_token"])

        assert_equal "awaiting-approval", auth_data["prompt"]
      end

      test "a signup without sign_in hands back no transfer token" do
        body = sign_up(email: "ada@example.com", password: PASSWORD)

        assert_response :created
        assert_nil body["session_transfer_token"]
        assert_equal 0, within(@tenant) { Session.where(actor: actor).count }
      end

      test "a client without masks:signup is refused" do
        plain = signup_client(scopes: "openid profile email")

        body = sign_up(client: plain, email: "ada@example.com", password: PASSWORD)

        assert_response :forbidden
        assert_equal "unauthorized_client", body["error"]
        assert_equal 0, within(@tenant) { Actor.where(email: "ada@example.com").count }
      end

      test "a public client cannot sign people up" do
        public_client = signup_client(method: "none")

        body = sign_up(client: public_client, secret: nil, email: "ada@example.com", password: PASSWORD)

        assert_response :forbidden
        assert_equal "unauthorized_client", body["error"]
      end

      test "a wrong secret is refused" do
        body = sign_up(secret: "wrong", email: "ada@example.com", password: PASSWORD)

        assert_response :unauthorized
        assert_equal "invalid_client", body["error"]
      end

      test "a dynamically registered client never holds the scope" do
        registration = register(scope: "openid profile email masks:signup")

        if registration["client_id"]
          client = within(@tenant) { Client.find_by!(client_id: registration["client_id"]) }
          refute_includes client.scope_list, Scopes::SIGNUP

          body = sign_up(client: client, secret: registration["client_secret"], email: "ada@example.com", password: PASSWORD)

          assert_response :forbidden
          assert_equal "unauthorized_client", body["error"]
        else
          assert_equal "invalid_client_metadata", registration["error"]
        end
      end

      test "a policy without signup refuses" do
        policy!(key: "closed", signup: false)

        body = sign_up(email: "ada@example.com", password: PASSWORD)

        assert_response :forbidden
        assert_equal "access_denied", body["error"]
      end

      test "a hidden policy refuses" do
        policy!(key: "hidden", hidden: true, email: SignInPolicy::REQUIRED)

        body = sign_up(email: "ada@example.com", password: PASSWORD)

        assert_response :forbidden
        assert_equal "access_denied", body["error"]
        assert_equal 0, within(@tenant) { Actor.where(email: "ada@example.com").count }
      end

      test "refusals name the field and the reason" do
        policy!(key: "strict", email: SignInPolicy::REQUIRED, nickname: SignInPolicy::REQUIRED,
                phone: SignInPolicy::OPTIONAL, email_domains: [ "example.com" ])
        create_actor(@tenant, nickname: "ada", email: "ada@example.com")

        body = sign_up(nickname: "", email: "", password: "short")
        assert_response :bad_request
        assert_equal "invalid_request", body["error"]
        assert_includes refusals(body), [ "nickname", "missing-nickname" ]
        assert_includes refusals(body), [ "email", "missing-email" ]
        assert_includes refusals(body), [ nil, "missing-identifier" ]
        assert_includes refusals(body), [ "password", "short-password" ]

        body = sign_up(nickname: "grace", email: "grace@elsewhere.example", password: PASSWORD)
        assert_response :bad_request, body.inspect
        assert_equal [ [ "email", "signup-domain-refused" ] ], refusals(body)

        body = sign_up(nickname: "ada", email: "ada@example.com", password: PASSWORD)
        assert_response :bad_request, body.inspect
        assert_includes refusals(body), [ "nickname", "taken-nickname" ]
        assert_includes refusals(body), [ "email", "taken-email" ]

        body = sign_up(nickname: "grace", email: "grace@example.com", phone: "not a number", password: PASSWORD)
        assert_includes refusals(body), [ "phone", "invalid-phone" ]
      end

      test "a signup without a password invites the person" do
        body = with_mailer { sign_up(email: "ada@example.com", sign_in: true) }

        assert_response :created
        assert_equal "invited", body["status"]
        assert body["session_transfer_token"].present?
        assert_nil body["invitation_url"]
        assert_nil actor.password_digest
        within(@tenant) { assert Invitation.where(actor: actor).exists? }
        assert_equal [ "ada@example.com" ], ActionMailer::Base.deliveries.last.to
      end

      test "without mail the invitation link comes back to the app" do
        body = sign_up(email: "ada@example.com")

        assert_response :created
        assert_equal "invited", body["status"]
        assert_match %r{/invite/}, body["invitation_url"]
        assert_empty ActionMailer::Base.deliveries
      end

      test "a policy that confirms by link leaves the account pending confirmation" do
        policy!(key: "confirming", confirmation: SignInPolicy::LINK)

        body = sign_up(email: "ada@example.com", password: PASSWORD)

        assert_equal "pending_confirmation", body["status"]
        within(@tenant) { assert EmailVerification.where(actor: actor).exists? }
      end

      test "a policy that confirms by approval leaves the account pending approval" do
        policy!(key: "approving", confirmation: SignInPolicy::APPROVAL)

        body = sign_up(email: "ada@example.com", password: PASSWORD)

        assert_equal "pending_approval", body["status"]
        assert actor.pending_approval_at.present?
      end

      test "fields the policy does not ask for are dropped" do
        policy!(key: "nameless", phone: SignInPolicy::OFF)

        body = sign_up(email: "ada@example.com", phone: "+15555550100", password: PASSWORD)

        assert_response :created
        assert_nil body.dig("actor", "phone")
        assert_nil actor.phone
      end

      test "a password the policy does not offer is refused" do
        policy!(key: "passkeys", first_factors: [ "passkey" ], second_factors: [])

        body = sign_up(email: "ada@example.com", password: PASSWORD)

        assert_response :bad_request
        assert_equal [ [ "password", "factor-not-offered" ] ], refusals(body)
      end

      test "discovery names the endpoint" do
        get "/.well-known/openid-configuration"

        assert_equal "#{issuer_for(@tenant).url}/signup", JSON.parse(response.body)["signup_endpoint"]
      end
    end
  end
end
