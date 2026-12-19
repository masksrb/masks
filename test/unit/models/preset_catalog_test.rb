module Masks
  module Server
    require "test_helper"
    require "tmpdir"

    class PresetCatalogTest < ActiveSupport::TestCase
      setup do
        @root = Pathname(Dir.mktmpdir("presets"))
        @held = ::Rails.configuration.masks.presets_path
        ::Rails.configuration.masks.presets_path = @root.to_s
      end

      teardown do
        ::Rails.configuration.masks.presets_path = @held
        Extensions.clear!
        forget!
        FileUtils.remove_entry(@root)
      end

      def forget!
        [ ProviderPreset, AppPreset ].each { |catalog| catalog.instance_variable_set(:@definitions, nil) }
      end

      def write(relative, body)
        @root.join(relative).dirname.mkpath
        @root.join(relative).write(body)
        forget!
      end

      def refused(catalog)
        assert_raises(Extensions::Invalid) { catalog.all }.message
      end

      test "a provider preset in a file is offered beside the ones masks has" do
        write("providers/acme.yml", <<~YAML)
          name: Acme
          protocol: oidc
          issuer: https://{domain}
          asks: [domain]
          scopes: [openid, email]
          trusts_email: true
          guide: https://acme.example.com/apps
        YAML

        preset = ProviderPreset.find("acme")
        attributes = preset.attributes("domain" => "ID.example.com")

        assert_equal "Acme", preset.name
        assert_equal "https://id.example.com", attributes[:issuer]
        assert_equal "email openid", attributes[:scopes]
        assert_equal "acme", attributes[:preset]
        assert_equal %w[client_secret], preset.needs
        assert_not preset.custom?
        assert ProviderPreset.find("google")
      end

      test "an app preset in a file registers its redirects and fills in its settings" do
        write("apps/wiki.yaml", <<~YAML)
          name: Team wiki
          redirects: ["{base}/auth/{name}/callback"]
          asks:
            name: masks
          settings:
            OIDC_ISSUER: "{issuer}"
            OIDC_CLIENT_ID: "{client_id}"
        YAML

        preset = AppPreset.find("wiki")
        settings = preset.settings(base: "https://wiki.example.com", secret: "shh", client: Client.new(client_id: "abc"),
                                   issuer: Issuer.new(@tenant, "https://demo.auth.test"))

        assert_equal [ "https://wiki.example.com/auth/masks/callback" ], preset.redirect_uris(base: "https://wiki.example.com")
        assert_equal %w[openid profile email], preset.scopes
        assert_equal [ "https://demo.auth.test", "abc" ], settings.map { |setting| setting["value"] }
        assert_nil preset.guide
      end

      test "an app preset in a file declares an app" do
        write("apps/wiki.yml", "name: Team wiki\nredirects: ['{base}/callback']\n")

        within { Declared.new("tenants" => { @tenant.subdomain => { "apps" => { "wiki" => { "preset" => "wiki", "url" => "https://wiki.example.com" } } } }).apply! }

        assert_equal [ "https://wiki.example.com/callback" ], within { Client.find_by!(client_id: "wiki").redirect_uris }
      end

      test "a key a preset does not have is refused by name, with the file that holds it" do
        write("providers/acme.yml", "name: Acme\nprotocol: oidc\nisuer: https://acme.example.com\n")

        message = refused(ProviderPreset)

        assert_match "providers/acme.yml names isuer, which a preset does not have", message
      end

      test "a preset that cannot work is refused when it is read" do
        {
          "name: Acme\n" => "needs protocol",
          "name: Acme\nprotocol: ldap\n" => "protocol names ldap",
          "name: Acme\nprotocol: oidc\nissuer: https://{domain}\n" => "{domain}",
          "name: Acme\nprotocol: oidc\nasks: [planet]\n" => "asks names planet",
          "name: Acme\nprotocol: oidc\nguide: 'javascript:alert(1)'\n" => "guide must be an http or https URL",
          "name: Acme\nprotocol: oidc\ntrusts_email: 'yes'\n" => "trusts_email must be true or false",
          "name: Acme\nprotocol: oidc\nclaims: { shoe_size: size }\n" => "claims names shoe_size",
          "- a list\n" => "must be a mapping",
          "name: [\n" => "is not YAML masks can read"
        }.each do |body, expected|
          write("providers/acme.yml", body)

          assert_includes refused(ProviderPreset), expected
        end
      end

      test "an app preset may not hand out a scope that masks reserves, or use a name it does not ask for" do
        write("apps/wiki.yml", "name: Wiki\nredirects: ['{base}/cb']\nscopes: [openid, 'masks:manage']\n")
        assert_includes refused(AppPreset), "scopes may not name masks:manage"

        write("apps/wiki.yml", "name: Wiki\nredirects: ['{base}/{name}/cb']\n")
        assert_includes refused(AppPreset), "redirects names name"
      end

      test "a file may not take the key of a preset masks has" do
        write("apps/grafana.yml", "name: Grafana\nredirects: ['{base}/cb']\n")

        assert_includes refused(AppPreset), "uses the key grafana, which another preset already has"
      end

      test "a preset registered in Ruby is read by the same rules" do
        Masks.register_provider_preset("acme", name: "Acme", protocol: "oauth2", userinfo_url: "https://acme.example.com/me")
        Masks.register_app_preset("wiki", name: "Wiki", redirects: [ "{base}/cb" ], settings: { "Issuer" => "{issuer}" })

        assert_equal "https://acme.example.com/me", ProviderPreset.find("acme").attributes[:userinfo_url]
        assert_equal [ "https://wiki.example.com/cb" ], AppPreset.find("wiki").redirect_uris(base: "https://wiki.example.com")

        Masks.register_app_preset("wiki", name: "Wiki", redirect: [ "{base}/cb" ])

        assert_includes refused(AppPreset), "the registered preset wiki names redirect"
      end
    end
  end
end
