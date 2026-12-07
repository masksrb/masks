module Masks
  module Server
    require "test_helper"

    class SessionTransferTest < ActionDispatch::IntegrationTest
      setup do
        @actor = create_actor(email: "owner@probe.example.com", name: "Owner")
        @registration = register
        host! host_for(@tenant)
        @refresh = access_token_for(actor: @actor, registration: @registration)["refresh_token"]
      end

      def transfer(refresh = @refresh, registration: @registration)
        post "/session_transfer", params: {
          refresh_token: refresh,
          client_id: registration["client_id"],
          client_secret: registration["client_secret"]
        }

        JSON.parse(response.body)
      end

      def fresh_browser
        reset!
        host! host_for(@tenant)
      end

      def sessions
        within(@tenant) { Session.where(actor: @actor).count }
      end

      test "a transfer token signs a new browser in as the person the app signed in" do
        held = transfer
        assert_response :ok
        assert_equal "no-store", response.headers["Cache-Control"]
        assert_operator held["expires_in"], :<=, 60

        fresh_browser
        authorize(client_id: @registration["client_id"], session_transfer_token: held["session_transfer_token"])

        assert code_from.present?
        assert_equal 2, sessions
        within(@tenant) { assert Event.exists?(action: Event::SESSION_TRANSFERRED, actor: @actor) }
      end

      test "the new browser keeps the original sign-in's factors and time" do
        original = within(@tenant) { Session.find_by!(actor: @actor) }
        held = transfer

        fresh_browser
        authorize(client_id: @registration["client_id"], session_transfer_token: held["session_transfer_token"])

        moved = within(@tenant) { Session.where(actor: @actor).where.not(id: original.id).sole }
        assert_equal original.amr, moved.amr
        assert_equal original.authenticated_at.to_i, moved.authenticated_at.to_i
        assert_operator moved.expires_at, :<=, original.expires_at
      end

      test "a transfer token works once" do
        held = transfer["session_transfer_token"]

        fresh_browser
        authorize(client_id: @registration["client_id"], session_transfer_token: held)
        assert code_from.present?

        fresh_browser
        authorize(client_id: @registration["client_id"], session_transfer_token: held)
        assert awaiting_login?
      end

      test "a transfer token lasts a minute" do
        held = transfer["session_transfer_token"]

        travel 61.seconds do
          fresh_browser
          authorize(client_id: @registration["client_id"], session_transfer_token: held)
          assert awaiting_login?
        end
      end

      test "an app cannot transfer a sign-in with another app's refresh token" do
        other = register(client_name: "Other")

        assert_equal "invalid_request", transfer(registration: other)["error"]
        assert_response :bad_request
      end

      test "a sign-in that has ended cannot be transferred" do
        within(@tenant) { Session.where(actor: @actor).find_each(&:revoke!) }

        assert_equal "invalid_request", transfer["error"]
      end

      test "a browser signed in as someone else stays signed in as them" do
        held = transfer["session_transfer_token"]
        other = create_actor(nickname: "other", email: "other@probe.example.com", name: "Other")

        fresh_browser
        sign_in_as(other)
        authorize(client_id: @registration["client_id"], session_transfer_token: held)

        assert_equal 1, sessions
      end
    end
  end
end
