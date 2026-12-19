require "test_helper"

class SignInPageTest < ActionDispatch::IntegrationTest
  setup { Rails.application.load_seed }

  test "the sign-in page has the shop's logo, its help address, and its wording" do
    get masks_server.login_path

    assert_response :success
    assert_select "a[href='/'] img[src='/logo.svg']"
    assert_select "#help a[href='mailto:help@example.com']"
    assert_select "#login h1", "Welcome back"
    assert_select "#login label", /Your email/
  end

  test "the script that draws the page gets the same wording" do
    get masks_server.login_path

    copy = JSON.parse(css_select("#login").first["data-auth"]).to_json

    assert_includes copy, "Welcome back"
    assert_includes copy, "Your email"
  end

  test "the sign-in page still signs a person in" do
    post masks_server.login_path, params: { event: "identify", identifier: "ada" }, as: :json
    post masks_server.login_path, params: { event: "password", password: "shop-development" }, as: :json

    assert_response :success
    assert_event "session.started", actor: actor("ada")
  end
end
