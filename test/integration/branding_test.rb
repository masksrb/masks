module Masks
  module Server
    require "test_helper"
    require "vips"

    class BrandingTest < ActionDispatch::IntegrationTest
      setup do
        host! host_for(@tenant)
        @actor = create_actor(nickname: "ada")
      end

      def png
        ::Vips::Image.black(300, 300).cast(:uchar).pngsave_buffer
      end

      test "a tenant's logo and color reach the sign-in page" do
        within do
          TenantLogo.store!(@tenant, png)
          @tenant.update!(accent_color: "#FFDD00")
        end

        get "/login"

        assert_match %(class="auth-mark auth-mark-logo"), response.body
        assert_match "--field: #ffdd00;", response.body, "the page behind the sheet is the tenant's own color"
        assert_match "--field-ink: #000000;", response.body, "a light color gets dark text"
        assert_match "--signal: #806e00;", response.body, "yellow text is darkened until it reads on the light page"

        get "/logo", params: { v: @tenant.reload.logo_digest, size: 64 }

        assert_response :ok
        assert_equal Pictures::CONTENT_TYPE, response.media_type
        assert_match "immutable", response.headers["Cache-Control"]
      end

      test "a dark color gets light text, and no color leaves masks' own" do
        within { @tenant.update!(accent_color: "#112244") }
        get "/login"
        assert_match "--field-ink: #ffffff;", response.body
        assert_match "--signal: #879ec9;", response.body, "navy text is lightened until it reads on the dark page"

        within { @tenant.update!(accent_color: "") }
        get "/login"
        assert_no_match "--signal:", response.body
      end

      test "a background color fills the page in light mode and dark mode, and colors the browser's frame" do
        within { @tenant.update!(accent_color: "#FFDD00", background_color: "#4A4BE2") }

        get "/login"

        assert_match(/\.auth-page \{\s+--field: #4a4be2;\s+--field-ink: #ffffff;\s+--seal: #ffffff;\s+--seal-ink: #4a4be2;/, response.body)
        assert_select "meta[name='theme-color'][content='#4a4be2']"
        assert_match "--signal: #806e00;", response.body, "buttons keep the accent color"

        within { @tenant.update!(background_color: "") }
        get "/login"

        assert_select "meta[name='theme-color']", 0
        assert_match "--field: #ffdd00;", response.body, "the page goes back to the accent color"
      end

      test "a background color that is not a hex color is refused, and one that skipped validation never reaches the page" do
        assert_raises(ActiveRecord::RecordInvalid) { within { @tenant.update!(background_color: "red; } body { display: none") } }

        within { @tenant.update_column(:background_color, "#000</style><script>alert(1)</script>") }
        get "/login"

        assert_no_match "<script>alert", response.body
        assert_select "meta[name='theme-color']", 0
      end

      test "a color that skipped validation never reaches the page" do
        within { @tenant.update_column(:accent_color, "#000</style><script>alert(1)</script>") }

        get "/login"

        assert_no_match "<script>alert", response.body
      end

      test "a color that is not a hex color is refused" do
        assert_raises(ActiveRecord::RecordInvalid) { within { @tenant.update!(accent_color: "red; } body { display: none") } }
      end

      test "a tenant without a logo shows its initial and no logo is served" do
        get "/login"
        assert_match %(<span class="auth-mark" aria-hidden="true">D</span>), response.body

        get "/logo"
        assert_response :not_found
      end
    end
  end
end
