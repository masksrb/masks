require "test_helper"

class PagesTest < ActionDispatch::IntegrationTest
  test "a visitor reads the home page and sees a link to sign in" do
    get root_path

    assert_response :success
    assert_select "header a", "Sign in"
  end

  test "a visitor is sent to sign in, and back to the dashboard after" do
    get dashboard_path

    assert_redirected_to masks_server.login_path(return_to: dashboard_path)
  end

  test "a signed-in person sees the dashboard and their name" do
    sign_in "ada", name: "Ada Lovelace"

    get dashboard_path

    assert_response :success
    assert_select "header", /Ada Lovelace/
    assert_select "main p", "Signed in as ada."
  end

  test "reports are open to people who hold the reports scope" do
    sign_in "ada"
    get reports_path
    assert_response :forbidden

    sign_in "grace", scopes: "reports"
    get reports_path
    assert_response :success
  end
end
