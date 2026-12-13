module Masks
  module Server
    require "test_helper"

    class LoginHintTest < ActionDispatch::IntegrationTest
      setup do
        @registration = register
        create_actor(nickname: "owner", password: "a-long-enough-password")
        host! host_for(@tenant)
      end

      test "a login_hint prefills the account name on the sign-in prompt" do
        authorize(client_id: @registration["client_id"], login_hint: "  ada  ")

        assert_response :success
        assert_equal "identify", auth_data["prompt"]
        assert_equal "ada", auth_data["hint"]
        assert_nil auth_data["identifier"]
      end

      test "a sign-in without a hint, or one past the first screen, carries none" do
        authorize(client_id: @registration["client_id"])

        assert_response :success
        assert_nil auth_data["hint"]

        create_actor(nickname: "ada", password: "a-long-enough-password")
        authorize(client_id: @registration["client_id"], login_hint: "someone-else")
        post "/login", params: { event: "identify", identifier: "ada", rid: current_rid }, as: :json

        assert_nil JSON.parse(response.body)["hint"]
        assert_equal "ada", JSON.parse(response.body)["identifier"]
      end

      test "a hint longer than an address is cut, never refused" do
        authorize(client_id: @registration["client_id"], login_hint: "a" * 400)

        assert_response :success
        assert_equal 254, auth_data["hint"].length
      end
    end
  end
end
