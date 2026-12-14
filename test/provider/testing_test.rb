require_relative "test_helper"

class TestingTest < ActionDispatch::IntegrationTest
  include Masks::Testing

  setup { host! "app.test" }
  teardown { Masks::Server::Tenancy.clear! }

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

  test "a signed-in actor without the scope gets 403 from a token mask" do
    sign_in "ada"

    get "/api/things", headers: { "Accept" => "application/json" }

    assert_response :forbidden
    assert_match "insufficient_scope", response.headers["WWW-Authenticate"]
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
