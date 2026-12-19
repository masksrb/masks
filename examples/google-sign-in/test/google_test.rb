require "test_helper"
require "webmock/minitest"

class GoogleTest < ActionDispatch::IntegrationTest
  KEY = OpenSSL::PKey::RSA.new(2048)

  setup do
    ENV["GOOGLE_CLIENT_ID"] = "shop.apps.googleusercontent.com"
    ENV["GOOGLE_CLIENT_SECRET"] = "a-secret-from-google"
    Rails.application.load_seed
  end

  test "the sign-in page offers Google and sends the person there" do
    get "/dashboard"
    follow_redirect!
    assert_select "#login button", "Continue with Google"

    google = ask_for_google

    assert_equal "accounts.google.com", google.host
    assert_equal "shop.apps.googleusercontent.com", google.query_values["client_id"]
    assert_equal "http://www.example.com/auth/login/provider/google/callback", google.query_values["redirect_uri"]
  end

  test "a person comes back from Google signed in, with an account" do
    get "/dashboard"
    follow_redirect!
    come_back_as "ada@example.com"

    get "/dashboard"

    assert_response :success
    assert_select "p", "Signed in as ada@example.com."
  end

  test "an address at another domain gets no account" do
    get masks_server.login_path
    come_back_as "eve@elsewhere.example"

    get "/dashboard"

    assert_redirected_to masks_server.login_path(return_to: "/dashboard")
    assert_event "connection.refused"
  end

  private

    def ask_for_google
      post masks_server.login_path, params: { event: "provider", provider: "google" }, as: :json
      Addressable::URI.parse(response.parsed_body["redirectTo"])
    end

    def come_back_as(email)
      asked = ask_for_google.query_values
      token = JWT.encode({ iss: "https://accounts.google.com", aud: asked["client_id"], sub: email, nonce: asked["nonce"],
                           email: email, email_verified: true, iat: Time.now.to_i, exp: 5.minutes.from_now.to_i },
                         KEY, "RS256", kid: "google-key")

      stub_request(:get, "https://www.googleapis.com/oauth2/v3/certs")
        .to_return_json(body: { keys: [ JWT::JWK.new(KEY, kid: "google-key", alg: "RS256", use: "sig").export ] })
      stub_request(:post, "https://oauth2.googleapis.com/token")
        .with(body: hash_including("client_secret" => "a-secret-from-google"))
        .to_return_json(body: { access_token: "from-google", id_token: token, expires_in: 3600 })

      get masks_server.login_provider_callback_path(key: "google"), params: { code: "a-code", state: asked["state"] }
    end
end
