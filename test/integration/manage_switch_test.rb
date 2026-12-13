module Masks
  module Server
    require "test_helper"

    class ManageSwitchTest < ActionDispatch::IntegrationTest
      setup do
        host! host_for(@tenant)
        @owner = create_actor(@tenant, nickname: "owner", scopes: Scopes::MANAGE)
      end

      test "with manage off, the console and its API are gone, and the account page stops linking to it" do
        with_masks_config(manage: false) do
          get "/manage"
          assert_response :not_found

          get "/manage/clients/whatever"
          assert_response :not_found

          post "/manage/graphql", params: { query: "{ tenant { name } }" }
          assert_response :not_found

          sign_in_as(@owner)
          get "/"

          assert_response :success
          assert_select "a[href=?]", "/manage", count: 0
        end

        get "/manage"
        assert_response :success
      end

      test "with manage off, an empty tenant has no setup screen, and signup follows the policy" do
        fresh = other_tenant
        host! host_for(fresh)

        with_masks_config(manage: false) do
          get "/login"

          assert_response :success
          assert_no_match "Set up", response.body
          assert fresh.set_up?

          post "/login", params: { event: "signup", token: fresh.setup_token!, nickname: "first",
                                   email: "first@example.com", password: "a-long-enough-password",
                                   password_confirmation: "a-long-enough-password" }, as: :json

          assert_not within(fresh) { Actor.exists?(nickname: "first") }
        end

        get "/login"
        assert_match "Set up", response.body
      end

      test "with manage on, a manager's account page links to it" do
        sign_in_as(@owner)
        get "/"

        assert_select "a[href=?]", "/manage"
      end
    end
  end
end
