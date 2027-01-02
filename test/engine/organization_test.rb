require_relative "test_helper"

class OrganizationTest < EngineIntegrationTest
  def signed_in_to(organization = nil)
    connect!

    get organization ? "/auth?organization=#{organization}" : "/auth", headers: host
    landed = issuer.authorize!(response.location)

    get "/auth/callback?code=#{landed[:code]}&state=#{landed[:state]}", headers: host

    landed
  end

  def account
    get "/auth/session", headers: host.merge("HTTP_ACCEPT" => "application/json")

    json
  end

  test "an organization named on the way in travels to authorize" do
    landed = signed_in_to("acme")

    assert_equal [ "acme" ], landed[:query]["organization"]
  end

  test "a key that could not be an organization's is dropped rather than sent" do
    landed = signed_in_to(CGI.escape("acme&prompt=none"))

    assert_nil landed[:query]["organization"]
    assert_nil landed[:query]["prompt"]
  end

  test "an app can name the organization from the request" do
    configure!(organization: ->(request) { request.params[:tenant_org] })
    connect!

    get "/auth?tenant_org=globex", headers: host

    assert_equal "globex", URI.decode_www_form(URI.parse(response.location).query).to_h["organization"]
  end

  test "a sign-in for one organization is nobody where the app asks for another" do
    configure!(issuer: ->(_request) { TestIssuer.current.url_for("pool") },
               organization: ->(request) { request.host.split(".").first })
    CREDENTIALS.connect!("acme.app.test")
    issuer.role = "owner"
    connect!

    get "/auth", headers: host
    landed = issuer.authorize!(response.location)
    get "/auth/callback?code=#{landed[:code]}&state=#{landed[:state]}", headers: host

    assert_equal [ SUBDOMAIN ], landed[:query]["organization"]
    assert_equal true, account["signed_in"]
    assert_equal SUBDOMAIN, account.dig("organization", "key")

    elsewhere = { "HTTP_HOST" => "acme.app.test" }

    get "/auth/session", headers: elsewhere.merge("HTTP_ACCEPT" => "application/json")

    assert_not_equal true, json["signed_in"], "one issuer serves both, so only the organization tells them apart"

    delete "/auth/handshake", headers: elsewhere

    assert CREDENTIALS["acme.app.test"]
    assert_equal true, account["signed_in"]
  end

  test "an app with a host for each organization asks for one connection that covers them all" do
    configure!(organization: ->(request) { request.host.split(".").first }, organization_addresses: true)

    post "/auth/handshake", headers: host
    asked = URI.decode_www_form(URI.parse(response.location).query)

    assert_equal [ "http://{organization}.app.test/mcp" ], asked.filter_map { |name, value| value if name == "resource" }
    assert_equal [ "http://{organization}.app.test/auth/callback" ], asked.filter_map { |name, value| value if name == "redirect_uris" }
    assert_equal [ "http://demo.app.test/auth/handshake/callback" ], asked.filter_map { |name, value| value if name == "return_to" }
  end

  test "an app that names an organization from elsewhere keeps its whole addresses" do
    configure!(organization: ->(_request) { "acme" }, organization_addresses: true)

    post "/auth/handshake", headers: host

    assert_no_match(/organization%7D|\{organization\}/, response.location)
  end

  FRONT = { "HTTP_HOST" => "app.test" }.freeze

  def front_door!
    configure!(issuer: ->(_request) { TestIssuer.current.url_for("pool") },
               organization: ->(request) { request.host.split(".").first unless request.host == "app.test" },
               organization_addresses: true, front_door: -> { "http://app.test" })
  end

  test "a connection asked for at the front door covers every organization and the front door" do
    front_door!

    post "/auth/handshake", headers: FRONT
    asked = URI.decode_www_form(URI.parse(response.location).query)
    named = ->(name) { asked.filter_map { |key, value| value if key == name } }

    assert_equal [ "http://{organization}.app.test/mcp" ], named.call("resource")
    assert_equal [ "http://{organization}.app.test/auth/callback", "http://app.test/auth/callback" ], named.call("redirect_uris")
    assert_equal [ "http://app.test/auth/handshake/callback" ], named.call("return_to")
    assert_includes named.call("scope").first.split, "memberships"
  end

  test "a connection asked for at one organization's address covers the front door too" do
    front_door!

    post "/auth/handshake", headers: host
    asked = URI.decode_www_form(URI.parse(response.location).query)

    assert_equal [ "http://{organization}.app.test/auth/callback", "http://app.test/auth/callback" ],
                 asked.filter_map { |key, value| value if key == "redirect_uris" }
  end

  test "the front door signs a person in to no organization and asks for the list" do
    front_door!
    CREDENTIALS.connect!("app.test")

    get "/auth", headers: FRONT
    query = URI.decode_www_form(URI.parse(response.location).query).to_h

    assert_equal "openid profile email memberships", query["scope"]
    assert_nil query["organization"]
    assert_nil query["resource"]
    assert_equal "http://app.test/auth/callback", query["redirect_uri"]
  end

  test "a sign-in for one organization is nobody at the front door" do
    front_door!
    CREDENTIALS.connect!("app.test")
    issuer.role = "owner"
    connect!

    get "/auth", headers: host
    landed = issuer.authorize!(response.location)
    get "/auth/callback?code=#{landed[:code]}&state=#{landed[:state]}", headers: host

    assert_equal true, account["signed_in"]

    get "/auth/session", headers: FRONT.merge("HTTP_ACCEPT" => "application/json")

    assert_not_equal true, json["signed_in"]
  end

  test "the account names the organization and the role held in it" do
    issuer.role = "owner"
    signed_in_to("acme")

    assert_equal({ "id" => "org-acme", "key" => "acme", "name" => "Acme", "role" => "owner" }, account["organization"])
  end

  test "the account lists every organization the person belongs to" do
    signed_in_to("acme")

    assert_equal %w[acme initech], account["organizations"].map { |held| held["key"] }
    assert_equal "member", account["organizations"].last["role"]
  end

  test "switching organizations signs in again naming the other one" do
    signed_in_to("acme")

    get "/auth?organization=initech&return_to=%2Fdashboard", headers: host

    query = URI.decode_www_form(URI.parse(response.location).query).to_h

    assert_equal "initech", query["organization"]
  end

  test "an account signed in without an organization names none" do
    signed_in_to

    assert_nil account["organization"]
    assert_nil account["organizations"]
  end

  test "a page for owners lets an owner in" do
    issuer.role = "owner"
    signed_in_to("acme")

    get "/owners", headers: host

    assert_response :success
    assert_equal "owners of acme", response.body
  end

  test "a page for owners refuses a member, and says why" do
    signed_in_to("acme")

    get "/owners", headers: host.merge("HTTP_ACCEPT" => "application/json")

    assert_response :forbidden
    assert_equal "insufficient_role", json["error"]
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "a page for owners refuses a person signed in to no organization" do
    signed_in_to

    get "/owners", headers: host.merge("HTTP_ACCEPT" => "application/json")

    assert_response :forbidden
    assert_equal "insufficient_organization", json["error"]
  end

  test "a page for owners sends a signed-out browser to sign in first" do
    connect!

    get "/owners", headers: host

    assert_redirected_to "/auth/?return_to=%2Fowners"
  end

  test "a refresh picks up the role the person holds now" do
    signed_in_to("acme")

    issuer.role = "owner"

    travel 2.hours do
      assert_equal "owner", account.dig("organization", "role")

      get "/owners", headers: host

      assert_response :success
    end
  end
end
