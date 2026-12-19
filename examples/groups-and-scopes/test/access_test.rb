require "test_helper"

class AccessTest < ActionDispatch::IntegrationTest
  setup { Rails.application.load_seed }

  test "the staff page is open to the people in the group" do
    assert_equal({ "ada" => 200, "grace" => 200, "alan" => 403 }, statuses(staff_path))
  end

  test "the reports page is open to the person who holds the scope" do
    assert_equal({ "ada" => 200, "grace" => 403, "alan" => 403 }, statuses(reports_path))
  end

  test "the back office signs in the people in the group" do
    open_back_office_as "grace"

    assert_match %r{\Ahttps://office\.example\.com/callback\?.*code=}, response.location
  end

  test "the back office refuses everyone else" do
    open_back_office_as "alan"

    assert_match %r{/auth/authorize/refused}, response.location
    follow_redirect!
    assert_response :forbidden
  end

  private

    def statuses(path)
      %w[ada grace alan].index_with do |nickname|
        sign_in nickname
        get path
        response.status
      end
    end

    def open_back_office_as(nickname)
      post masks_server.login_path, params: { event: "identify", identifier: nickname }, as: :json
      post masks_server.login_path, params: { event: "password", password: "shop-development" }, as: :json

      get masks_server.authorize_path, params: {
        client_id: "back-office", redirect_uri: "https://office.example.com/callback", response_type: "code",
        scope: "openid", code_challenge: "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", code_challenge_method: "S256"
      }
    end
end
