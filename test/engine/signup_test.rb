require_relative "test_helper"

class SignupTest < EngineIntegrationTest
  setup do
    issuer.signups.clear
  end

  def json_headers
    host.merge("HTTP_ACCEPT" => "application/json")
  end

  def params(**fields)
    { signup: { email: "ada@example.com", name: "Ada", password: "a-long-enough-password" }.merge(fields) }
  end

  test "a custom form signs a person up and hands the browser to masks with the transfer token" do
    connect!

    post "/signups", params: params.merge(return_to: "/welcome"), headers: host

    assert_response :redirect
    landed = URI.parse(response.location)
    query = URI.decode_www_form(landed.query).to_h
    assert_equal "/auth/", landed.path
    assert_match(/\Atransfer-/, query["session_transfer_token"])
    assert_equal "/welcome", query["return_to"]

    signup = issuer.signups.last
    assert_equal "ada@example.com", signup["email"]
    assert_equal "Ada", signup["name"]
    assert_equal "a-long-enough-password", signup["password"]
    assert_equal "true", signup["sign_in"]
    assert_equal "test-client", signup["client_id"]

    get response.location, headers: host

    assert_response :redirect
    forwarded = URI.decode_www_form(URI.parse(response.location).query).to_h
    assert_equal query["session_transfer_token"], forwarded["session_transfer_token"]
  end

  test "a refusal lands on the form field in plain words" do
    connect!

    post "/signups", params: params, headers: host
    assert_response :redirect

    post "/signups", params: params, headers: host

    assert_response :unprocessable_entity
    assert_equal "Email An account already uses that email address.", response.body
  end

  test "a short password is refused on the password field" do
    connect!

    post "/signups", params: params(password: "short"), headers: host

    assert_response :unprocessable_entity
    assert_equal "Password Use a longer password.", response.body
  end

  test "a JSON request gets the redirect or the errors by field" do
    connect!

    post "/signups", params: params.merge(return_to: "/welcome"), headers: json_headers

    assert_response :success
    assert_equal "active", json["status"]
    assert_match(%r{\A/auth/\?.*session_transfer_token=transfer-}, json["redirect"])

    post "/signups", params: params, headers: json_headers

    assert_response :unprocessable_entity
    assert_equal [ "An account already uses that email address." ], json.dig("errors", "email")
    assert_equal [ { "field" => "email", "reason" => "taken-email" } ], json["refusals"]
  end

  test "a refusal of the whole signup lands on base in plain words" do
    connect!

    post "/signups", params: params(email: "ada@closed.example"), headers: host

    assert_response :unprocessable_entity
    assert_equal "Signup is not available right now.", response.body

    post "/signups", params: params(email: "ada@closed.example"), headers: json_headers

    assert_response :unprocessable_entity
    assert_equal [ "Signup is not available right now." ], json.dig("errors", "base")
    assert_equal [ { "reason" => "unavailable" } ], json["refusals"]
  end

  test "an unconnected app cannot sign anyone up" do
    post "/signups", params: params, headers: host

    assert_response :internal_server_error
    assert_match(/has not shaken hands/, response.body)
    assert_empty issuer.signups
  end
end
