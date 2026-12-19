module Masks
  module Server
    require "test_helper"

    class TenantFileTest < ActionDispatch::IntegrationTest
      RESULT = "result { changes { section key added settings } missing { where name } messages }".freeze
      WIKI = { "apps" => { "wiki" => { "redirect_uris" => [ "https://wiki.example/cb" ] } } }.freeze

      setup do
        host! host_for(@tenant)
        @owner = create_actor(@tenant, nickname: "owner", scopes: "openid profile email masks:manage")
        @client = create_client(@tenant, allowed_scopes: "openid profile email #{Scopes.join(ManageRoles::SCOPES)}",
                                         approved_at: Time.current, grant_types: %w[authorization_code refresh_token])
        within do
          EventStream.create!(key: "siem", name: "SIEM", url: "https://siem.example/in", secret: "the-signing-secret-of-the-stream")
        end
      end

      def bearer_for(actor)
        reset!
        host! host_for(@tenant)
        sign_in_as(actor)
        authorize(client_id: @client.client_id, scope: "openid #{Scopes.join(ManageRoles::SCOPES)}", resource: issuer_for(@tenant).manage_resource)
        consent! if awaiting_consent?

        token(grant_type: "authorization_code", code: code_from, redirect_uri: OidcFlow::REDIRECT_URI,
              code_verifier: verifier, client_id: @client.client_id)["access_token"]
      end

      def ask(query, held, **variables)
        post "/manage/graphql", params: { query: query, variables: variables }.to_json,
                                headers: { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "Bearer #{held}" }
        JSON.parse(response.body)
      end

      def send_file_to(mutation, held, document)
        file = Tempfile.new([ "tenant", ".yml" ]).tap { |io| io.write(document.to_yaml) && io.rewind }

        post "/manage/graphql", headers: { "HTTP_AUTHORIZATION" => "Bearer #{held}" }, params: {
          operations: { query: "mutation($file: Upload!) { #{mutation}(file: $file) { #{RESULT} } }", variables: { file: nil } }.to_json,
          map: { "0" => [ "variables.file" ] }.to_json, "0" => Rack::Test::UploadedFile.new(file.path, "application/yaml")
        }
        JSON.parse(response.body)
      end

      def link(held, secrets: false)
        body = ask("mutation($secrets: Boolean!) { exportTenant(secrets: $secrets) { url } }", held, secrets: secrets)
        refute_includes response.body, "the-signing-secret-of-the-stream"

        URI.parse(body.dig("data", "exportTenant", "url")).path
      end

      test "an owner downloads the tenant without secrets, and the download is recorded" do
        get link(bearer_for(@owner))

        assert_response :success
        assert_equal "no-store", response.headers["Cache-Control"]
        assert_match(/attachment; filename="#{@tenant.subdomain}-[\d-]+\.yml"/, response.headers["Content-Disposition"])
        held = YAML.safe_load(response.body)
        assert_equal "TENANT_STREAM_SIEM_SECRET", held.dig("event_streams", "siem", "secret_env")
        refute_includes response.body, "the-signing-secret-of-the-stream"

        event = within { Event.find_by!(action: Event::TENANT_EXPORTED) }
        assert_equal [ @owner.id, false ], [ event.by_id, event.details["secrets"] ]
      end

      test "secrets need a recent sign-in, and nothing is recorded until the file is handed over" do
        path = link(bearer_for(@owner), secrets: true)
        within { Session.update_all(authenticated_at: (Session::FRESHNESS + 1.minute).ago) }

        get path

        assert_redirected_to %r{/login\?return_to=%2Fmanage%2Fsettings}
        refute within { Event.exists?(action: Event::TENANT_EXPORTED) }
      end

      test "a fresh sign-in downloads the secrets" do
        get link(bearer_for(@owner), secrets: true)

        assert_response :success
        assert_match "with-secrets", response.headers["Content-Disposition"]
        assert_includes response.body, "the-signing-secret-of-the-stream"
        assert_equal true, within { Event.find_by!(action: Event::TENANT_EXPORTED).details["secrets"] }
      end

      test "a link works only for the person who asked, in this tenant, while they are an owner" do
        path = link(bearer_for(@owner))
        other = create_actor(@tenant, nickname: "second", scopes: "openid masks:manage")

        reset!
        host! host_for(@tenant)
        get path
        assert_response :forbidden

        sign_in_as(other)
        get path
        assert_response :forbidden

        reset!
        host! host_for(other_tenant)
        get path
        assert_response :not_found

        reset!
        host! host_for(@tenant)
        sign_in_as(@owner)
        within { @owner.reload.update!(scopes: "openid masks:manage:read") }
        get path
        assert_response :forbidden
      end

      test "only an owner exports, previews, or imports" do
        held = bearer_for(create_actor(@tenant, nickname: "guard", scopes: "openid #{ManageRoles::SECURITY}"))

        assert_match "needs masks:manage", ask("mutation { exportTenant { url } }", held).dig("errors", 0, "message")
        %w[previewTenantImport importTenant].each do |mutation|
          assert_match "needs masks:manage", send_file_to(mutation, held, WIKI).dig("errors", 0, "message")
        end
        refute within { Client.exists?(client_id: "wiki") }
      end

      test "a preview lists the change, and the import makes it in this tenant only" do
        held = bearer_for(@owner)
        kept = other_tenant.name

        result = send_file_to("previewTenantImport", held, WIKI).dig("data", "previewTenantImport", "result")
        assert_equal [ { "section" => "apps", "key" => "wiki", "added" => true, "settings" => [] } ], result["changes"]
        assert_equal [ "Wiki gets a new client secret." ], result["messages"].map(&:capitalize)
        refute within { Client.exists?(client_id: "wiki") }

        result = send_file_to("importTenant", held, WIKI).dig("data", "importTenant", "result")
        secret = result["messages"].first[/client secret (\S+)\. /, 1]
        assert within { Client.find_by!(client_id: "wiki").authenticate_secret(secret) }
        assert_equal @owner.id, within { Event.find_by!(action: Event::TENANT_IMPORTED).by_id }

        body = send_file_to("importTenant", held, { "tenants" => { other_tenant.subdomain => { "name" => "Taken" } } })
        assert_match "names tenants", body.dig("errors", 0, "message")
        assert_equal kept, other_tenant.reload.name
      end

      test "neither the log nor a refusal repeats what an uploaded file holds" do
        logged = StringIO.new
        was = ::Rails.logger
        held = bearer_for(@owner)
        document = { "event_streams" => { "x" => { "url" => "https://x.example/in", "secret" => "a-secret-inside-the-file" } }, "suspend_after" => [ 1 ] }

        ::Rails.logger = ActionController::Base.logger = ActiveRecord::Base.logger = ActiveSupport::Logger.new(logged)
        send_file_to("importTenant", held, document)
        refute_includes response.body, "a-secret-inside-the-file"
        send_file_to("importTenant", held, document.except("suspend_after"))
        get link(held, secrets: true)
        assert_includes response.body, "a-secret-inside-the-file"

        assert_match "imported file was refused", logged.string
        refute_includes logged.string, "a-secret-inside-the-file"
      ensure
        ::Rails.logger = ActionController::Base.logger = ActiveRecord::Base.logger = was
      end
    end
  end
end
