require_relative "test_helper"

class SignedInTest < EngineIntegrationTest
  setup do
    @heard = []
    Masks::Rails.config.signed_in = ->(masked) { @heard << [ masked.subject, masked.name ] }
  end

  teardown do
    Masks::Rails.config.signed_in = nil
    issuer.owner_name = "Test Owner"
  end

  def json_headers
    host.merge("HTTP_ACCEPT" => "application/json")
  end

  test "signed_in hears a sign-in with who signed in" do
    sign_in!

    assert_equal [ [ "actor-1", "Test Owner" ] ], @heard
  end

  test "signed_in takes the request too" do
    seen = []
    Masks::Rails.config.signed_in = ->(request, masked) { seen << [ request.path, masked.subject ] }

    sign_in!

    assert_equal [ [ "/auth/callback", "actor-1" ] ], seen
  end

  test "a refresh that changes the claims is heard again, and one that does not is not" do
    sign_in!

    travel 2.hours do
      get "/auth/session", headers: json_headers

      assert_response :success
    end

    assert_equal 1, @heard.size

    issuer.owner_name = "Ada Owner"

    travel 4.hours do
      get "/auth/session", headers: json_headers

      assert_response :success
      assert_equal "Ada Owner", json["name"]
    end

    assert_equal [ [ "actor-1", "Test Owner" ], [ "actor-1", "Ada Owner" ] ], @heard
  end

  test "nothing set hears nothing" do
    Masks::Rails.config.signed_in = nil

    sign_in!

    assert_empty @heard
  end
end
