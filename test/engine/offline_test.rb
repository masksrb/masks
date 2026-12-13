require_relative "test_helper"
require "net/http"

class OfflineTest < EngineIntegrationTest
  teardown do
    Masks::Rails.config.fake&.stop
    Masks::Rails.config.instance_variable_set(:@fake, nil)
  end

  def development
    ActiveSupport::EnvironmentInquirer.new("development")
  end

  test "offline mode signs the browser in against a fake masks inside the process" do
    fake = Masks::Rails.config.offline!(development)

    assert Masks::Rails.config.offline?
    assert_equal fake.url, Masks::Rails.config.issuer_for(nil)
    assert_equal "offline", Masks::Rails.config.client_id_for(nil)

    get "/auth", headers: host

    assert_response :redirect
    assert response.location.start_with?("#{fake.url}/authorize"), response.location

    back = Net::HTTP.get_response(URI(response.location))
    landed = URI.parse(back["Location"])

    assert_equal "/auth/callback", landed.path

    get "#{landed.path}?#{landed.query}", headers: host

    assert_response :redirect

    get "/auth/session", headers: host.merge("HTTP_ACCEPT" => "application/json")

    assert_response :success
    assert_equal true, json["signed_in"]
    assert_equal "ada", json["subject"]
    assert_equal "ada@example.com", json["email"]
  end

  test "a login_hint on the way in picks who the fake signs in" do
    fake = Masks::Rails.config.offline!(development)

    get "/auth?login_hint=bob", headers: host

    assert_includes response.location, "login_hint=bob"

    back = Net::HTTP.get_response(URI(response.location))
    landed = URI.parse(back["Location"])
    get "#{landed.path}?#{landed.query}", headers: host
    get "/auth/session", headers: host.merge("HTTP_ACCEPT" => "application/json")

    assert_equal "bob", json["subject"]
    assert_equal "bob@example.com", json["email"]
  end

  test "offline mode is the same fake on a second call" do
    fake = Masks::Rails.config.offline!(development)

    assert_same fake, Masks::Rails.config.offline!(development)
  end

  test "offline mode refuses to run in production" do
    error = assert_raises(Masks::Rails::Configuration::Unconfigured) do
      Masks::Rails.config.offline!(ActiveSupport::EnvironmentInquirer.new("production"))
    end

    assert_match "development and test only", error.message
    refute Masks::Rails.config.offline?
  end
end
