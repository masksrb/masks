require_relative "test_helper"

class TestingTest < ActionDispatch::IntegrationTest
  include Masks::Testing

  setup { host! "app.test" }

  teardown do
    Masks::Server::Tenancy.clear!
    Rails.cache.clear
  end

  test "sign_in with a nickname creates the actor and signs them in for every request" do
    signed = sign_in "ada"

    assert_kind_of Masks::Server::Actor, signed
    assert_equal "ada", signed.nickname

    get "/private"
    assert_response :success
    assert_equal "ada", response.body

    get "/private/deeper"
    assert_response :success
  end

  test "a controller with a signed-in actor runs inside their tenant, so the actor saves and reads like any record" do
    signed = sign_in "ada"
    Masks::Server::Tenancy.switch(masks_tenant) do
      Masks::Server::Group.create!(key: "staff", name: "Staff").tap { |group| group.actors << signed }
    end

    patch "/profile", params: { name: "Ada Lovelace" }

    assert_response :success
    assert_equal "Ada Lovelace", response.parsed_body["name"]
    assert_equal [ "staff" ], response.parsed_body["groups"]
    assert_equal 0, response.parsed_body["organizations"]
    assert_equal masks_tenant.subdomain, response.parsed_body["tenant"]

    Masks::Server::Tenancy.switch(masks_tenant) do
      assert_equal "Ada Lovelace", signed.reload.name
    end
  end

  test "a visitor's request runs in the app's tenant" do
    get "/profile"

    assert_response :success
    assert_equal masks_tenant.subdomain, response.parsed_body["tenant"]
  end

  test "sign_in finds an actor that already exists" do
    first = sign_in "ada"
    again = sign_in "ada"

    assert_equal first.id, again.id
  end

  test "sign_in takes an actor record" do
    held = actor "grace", email: "grace@example.invalid"

    sign_in held
    get "/private"

    assert_equal "grace", response.body
  end

  test "sign_out sends the next page request to sign in" do
    sign_in "ada"
    sign_out

    get "/private"

    assert_response :redirect
    assert_match "/auth/login", response.location
  end

  test "a signed-in actor who holds the scopes passes a token mask, without a token" do
    sign_in "ada", scopes: "read"

    get "/api/things", headers: { "Accept" => "application/json" }

    assert_response :success
    assert_equal "ada", JSON.parse(response.body)["actor"]
    assert_nil JSON.parse(response.body)["scopes"]
  end

  test "masks_scope? asks the signed-in actor when no token passed, and masks_token is nil" do
    sign_in "ada", scopes: "read"

    get "/api/orders", headers: { "Accept" => "application/json" }
    assert_response :forbidden

    Masks::Server::Tenancy.switch(masks_tenant) { Masks::Testing.actor.update!(scopes: "read orders") }

    get "/api/orders", headers: { "Accept" => "application/json" }
    assert_response :success
    assert_equal({ "orders" => [], "token" => false, "actor" => "ada" }, response.parsed_body)
  end

  test "a signed-in actor without the scope gets 403 from a token mask" do
    sign_in "ada"

    get "/api/things", headers: { "Accept" => "application/json" }

    assert_response :forbidden
    assert_match "insufficient_scope", response.headers["WWW-Authenticate"]
  end

  test "with_token sends an access token for the signed-in actor on every request, and the route reads it as a token" do
    sign_in "ada", scopes: "read orders"
    with_token scopes: "read"

    get "/api/things"
    assert_response :success
    assert_equal({ "actor" => "ada", "scopes" => "read" }, response.parsed_body)

    get "/api/orders"
    assert_response :forbidden

    with_token scopes: "read orders"
    get "/api/orders"
    assert_response :success
    assert_equal true, response.parsed_body["token"]
  end

  test "a token lacking the route's scope is refused the way a client's would be" do
    sign_in "ada"
    with_token scopes: "openid"

    get "/api/things"

    assert_response :forbidden
    assert_match "insufficient_scope", response.headers["WWW-Authenticate"]
  end

  test "with_token alone creates and uses the default actor, and a token is not a session" do
    with_token scopes: "read"

    get "/api/things"
    assert_response :success
    assert_equal "ada", response.parsed_body["actor"]

    get "/private"
    assert_response :redirect
  end

  test "sign_out drops the token too" do
    with_token scopes: "read"
    sign_out

    get "/api/things"

    assert_response :unauthorized
  end

  test "assert_event finds what the provider recorded for the tenant" do
    password = "a-long-enough-password"
    held = actor "grace", password: password

    post "/auth/login", params: { event: "identify", identifier: "grace" }, as: :json
    post "/auth/login", params: { event: "password", password: password }, as: :json

    assert_event "session.started", actor: held
    assert_event "session.started"
    assert_no_event "login.refused", actor: held

    error = assert_raises(Minitest::Assertion) { assert_event "password.changed", actor: held }
    assert_match "no password.changed event was recorded", error.message
    assert_match "session.started", error.message
  end

  test "assert_event narrows by a detail of the event" do
    held = actor "hopper", password: "a-long-enough-password"

    post "/auth/login", params: { event: "identify", identifier: "hopper" }, as: :json
    post "/auth/login", params: { event: "password", password: "not-the-password" }, as: :json

    assert_event "login.refused", actor: held, factor: "password"
    assert_no_event "login.refused", actor: held, factor: "otp"
  end

  test "the signed-in actor is cleared when the test ends" do
    sign_in "ada"

    assert Masks::Testing.actor

    run_callbacks(:teardown)

    assert_nil Masks::Testing.actor
  end

  test "actor finds or creates on the configured tenant without signing in" do
    held = actor "linus", scopes: "orders"

    assert_equal "app", Masks::Server::Tenancy.switch(masks_tenant) { Masks::Server::Actor.find(held.id).tenant.subdomain }
    assert held.holds?("orders")

    get "/private"
    assert_response :redirect
  end

  test "a request that sets its own actor keeps it" do
    sign_in "ada"
    other = actor "other"

    get "/private", env: { "masks.actor" => other }

    assert_equal "other", response.body
  end
end
