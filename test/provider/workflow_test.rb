require_relative "test_helper"
require_relative "../support/solves_work"

class WorkflowTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include Masks::Server::SolvesWork

  PASSWORD = "a-long-enough-password".freeze

  setup do
    host! "app.test"
    Post.delete_all
    PostJob.performed = nil
  end

  teardown do
    Masks::Server::Tenancy.clear!
    Rails.cache.clear
  end

  test "a person signs up from a masked page, uses the app, signs out, and signs in again" do
    nickname = "ada-#{SecureRandom.hex(3)}"

    get "/dashboard"
    follow_redirect!
    assert_response :success

    work = step("identify", identifier: nickname).dig("signup", "work")
    signed_up = step "signup", nickname: nickname, password: PASSWORD, password_confirmation: PASSWORD, **solve_work(work)

    assert_equal "protect", signed_up["prompt"], signed_up["warnings"].inspect

    signed_up = step "protect:done"
    assert signed_up["settled"], signed_up.slice("prompt", "warnings").inspect
    assert_equal "/dashboard", signed_up["redirectTo"]

    get signed_up["redirectTo"]
    assert_equal nickname, response.body

    perform_enqueued_jobs(only: PostJob) { post "/posts", params: { title: "First" } }
    assert_response :success
    assert_equal nickname, PostJob.performed[:actor]

    get "/"
    assert_select "li", "First by @#{nickname}"
    assert_select "a[href='/auth/']", "Account"

    get css_select("img.avatar").first["src"]
    assert_response :success
    assert_equal "image/svg+xml", response.media_type

    get "/auth/"
    assert_response :success
    assert_select "body", /#{nickname}/

    get "/"
    post css_select("form.button_to").first["action"]
    assert_response :redirect

    get "/"
    assert_equal "/auth/login?return_to=%2F", css_select("a").find { |link| link.text == "Sign in" }["href"]

    post "/posts", params: { title: "Second" }
    assert_response :unauthorized
    assert_equal [ "First" ], Post.pluck(:title)

    get "/auth/login", params: { return_to: "/dashboard" }
    signed_in = password_sign_in(nickname, PASSWORD)
    assert_equal "/dashboard", signed_in["redirectTo"]

    get "/dashboard"
    assert_equal nickname, response.body
  end

  test "a wrong password leaves the app closed, and the right one opens it" do
    nickname = "ada-#{SecureRandom.hex(3)}"
    create_actor(nickname)

    refused = password_sign_in(nickname, "not-the-password")
    assert_not refused["settled"]

    get "/dashboard"
    assert_response :redirect

    assert step("password", password: PASSWORD)["settled"]

    get "/dashboard"
    assert_response :success
  end

  test "a person who changes their password signs in with the new one, and the old one is refused" do
    nickname = "ada-#{SecureRandom.hex(3)}"
    create_actor(nickname)
    password_sign_in(nickname, PASSWORD)

    patch "/auth/account/password", params: { current_password: PASSWORD, password: "another-long-password" }
    assert_response :redirect
    delete "/auth/logout"

    get "/auth/login"
    assert_not password_sign_in(nickname, PASSWORD)["settled"]
    assert step("password", password: "another-long-password")["settled"]
  end

  test "the seeded account signs in with its password and a code, and the app waits for both" do
    body = password_sign_in("barbara", "shop-development")

    assert_equal "second-factor", body["prompt"], body.inspect

    get "/dashboard"
    assert_response :redirect

    body = step "otp", code: ROTP::TOTP.new("JBSWY3DPEHPK3PXP").now
    assert body["settled"], body.inspect

    get "/dashboard"
    assert_equal "barbara", response.body
  end

  test "a second run of the seed changes nothing" do
    counted = -> { Masks::Server::Tenancy.switch(tenant) { [ Masks::Server::Actor.count, Masks::Server::Tenant.count ] } }

    assert_no_difference(-> { counted.call.first }) { Rails.application.load_seed }
    assert_equal 1, counted.call.last
  end

  test "a suspended person is signed out of the app" do
    nickname = "ada-#{SecureRandom.hex(3)}"
    actor = create_actor(nickname)
    password_sign_in(nickname, PASSWORD)

    get "/dashboard"
    assert_response :success

    Masks::Server::Tenancy.switch(tenant) { actor.suspend!(reason: Masks::Server::Actor::MANAGER) }

    get "/dashboard"
    assert_response :redirect
  end

  private

    def tenant
      Masks::Server::Tenant.find_by!(subdomain: "app")
    end

    def create_actor(nickname)
      Masks::Server::Tenancy.switch(tenant) { Masks::Server::Actor.create!(nickname: nickname, password: PASSWORD) }
    end

    def step(event, **updates)
      post "/auth/login", params: { event: event }.merge(updates), as: :json
      JSON.parse(response.body)
    end

    def password_sign_in(nickname, password)
      step "identify", identifier: nickname
      step "password", password: password
    end
end
