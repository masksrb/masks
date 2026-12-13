module Masks
  module Server
    require "test_helper"

    class ViewOverrideTest < ActionDispatch::IntegrationTest
      OVERRIDES = ::Rails.root.join("app/views/masks/server")
      LAYOUTS = ::Rails.root.join("app/views/layouts/masks")

      setup do
        host! host_for(@tenant)
        create_actor(@tenant, nickname: "owner")
        ActionView::LookupContext::DetailsKey.clear
      end

      teardown do
        FileUtils.rm_rf(OVERRIDES)
        FileUtils.rm_rf(LAYOUTS)
        ActionView::LookupContext::DetailsKey.clear
      end

      test "a partial in the app's own views replaces masks' partial of the same name" do
        get "/login"
        assert_select "form#identify"

        write "logins/_identify.html.erb", '<p id="ours">Our own prompt for <%= login.tenant.name %></p>'
        ActionView::LookupContext::DetailsKey.clear

        get "/login"

        assert_response :success
        assert_select "p#ours", text: "Our own prompt for #{@tenant.name}"
        assert_select "form#identify", count: 0
      end

      test "a layout in the app's own views wraps every page masks renders" do
        write "../../layouts/masks/server/application.html.erb",
              "<html><body data-ours><%= yield %></body></html>"
        ActionView::LookupContext::DetailsKey.clear

        get "/login"

        assert_response :success
        assert_select "body[data-ours]"
        assert_select "form#identify"
      end

      private

        def write(path, source)
          file = OVERRIDES.join(path)
          file.dirname.mkpath
          file.write(source)
        end
    end
  end
end
