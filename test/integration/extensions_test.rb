module Masks
  module Server
    require "test_helper"
    require_relative "../support/upstream"

    class ::PagerSms < Senders::Sms
      self.label = "Pager"

      field :token, label: "Token", secret: true
      field :from, label: "From"

      def deliver(to:, body:)
        post_json("https://pager.example.com/send", { to: to, from: sender, text: body }, "Authorization" => "Bearer #{self[:token]}")
      end
    end

    class ::Twilio < Senders::Sms
    end

    class ::TermsStep < LoginState
      accepts :agree, :team

      handles "terms:accept" do
        login.store["terms"] = update(:team) if ActiveModel::Type::Boolean.new.cast(update(:agree))
      end

      prompts("terms") { login.store["terms"].blank? }

      def enabled?
        login.first_factored?
      end

      def as_json
        { "step" => { "event" => "terms:accept",
                      "fields" => [ { "name" => "agree", "type" => "checkbox" }, { "name" => "team", "type" => "text" } ] } }
      end
    end

    class ::AcmeFederation < Federation::OAuth2
      private

        def identify(tokens, _handoff, _params)
          { "id" => "acme-#{tokens['access_token']}", "email" => "ada@acme.test" }
        end
    end

    class ExtensionsTest < ActionDispatch::IntegrationTest
      include Federated

      teardown { Extensions.clear! }

      def ask(query)
        admin = create_actor(nickname: "admin", scopes: "openid masks:manage")
        client = create_client(allowed_scopes: "openid masks:manage", approved_at: Time.current)

        sign_in_as(admin)
        authorize(client_id: client.client_id, scope: "openid masks:manage", resource: issuer_for(@tenant).manage_resource)
        consent! if awaiting_consent?
        granted = token(grant_type: "authorization_code", code: code_from, redirect_uri: OidcFlow::REDIRECT_URI,
                        code_verifier: verifier, client_id: client.client_id)

        post "/manage/graphql", params: { query: query }.to_json,
                                headers: { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "Bearer #{granted['access_token']}" }

        JSON.parse(response.body)
      end

      def declare(document)
        within { Declared.new("tenants" => { @tenant.subdomain => document }).apply! }
      end

      test "a registered sender is listed beside the built-in ones, and is declared and delivers as they do" do
        Masks.register_sender "PagerSms"

        assert_includes Sender.services, ::PagerSms
        assert_equal "Pager", Sender.service_for("pager_sms").label

        declare("senders" => { "pager" => { "service" => "pager_sms", "config" => { "token" => "shh", "from" => "masks" } } })

        sent = stub_request(:post, "https://pager.example.com/send")
               .with(body: { to: "+15557654321", from: "masks", text: "hello" }, headers: { "Authorization" => "Bearer shh" })
               .to_return(status: 200, body: "{}")

        within do
          held = Sender.primary(Sender::SMS)

          assert_instance_of ::PagerSms, held
          held.deliver(to: "+15557654321", body: "hello")
        end

        assert_requested sent
      end

      test "the console offers what is registered, and adds it" do
        Masks.register_sender "PagerSms"
        Masks.register_protocol "acme", "AcmeFederation", name: "Acme ID"

        answer = ask(<<~GQL)
          mutation {
            createSender(key: "pager", name: "Pager", service: "pager_sms", config: { token: "shh", from: "masks" }) {
              sender { service label }
            }
            createProvider(key: "acme", name: "Acme", protocol: "acme", clientId: "id", clientSecret: "shh",
                           authorizationUrl: "https://acme.test/authorize", tokenUrl: "https://acme.test/token",
                           userinfoUrl: "https://acme.test/me") {
              provider { protocol protocolFamily protocolName }
            }
          }
        GQL

        assert_nil answer["errors"]
        assert_equal({ "service" => "pager_sms", "label" => "Pager" }, answer.dig("data", "createSender", "sender"))
        assert_equal({ "protocol" => "acme", "protocolFamily" => "oauth2", "protocolName" => "Acme ID" },
                     answer.dig("data", "createProvider", "provider"))
      end

      test "a sender that is no sender, or that takes a built-in name, is refused" do
        Masks.register_sender "String"
        assert_match "String must inherit from", assert_raises(Extensions::Invalid) { Extensions.validate! }.message

        Extensions.clear!
        Masks.register_sender "Nowhere"
        assert_match "no class by that name", assert_raises(Extensions::Invalid) { Extensions.validate! }.message

        Extensions.clear!
        Masks.register_sender ::Twilio
        assert_match "masks already has", assert_raises(Extensions::Invalid) { Extensions.validate! }.message
      end

      test "a registered login step asks its question before sign-in settles" do
        create_actor(nickname: "ada")
        Masks.register_login_step "TermsStep", before: "consent"

        body = sign_in_as(Struct.new(:nickname).new("ada"))

        assert_equal "terms", body["prompt"]
        assert_equal "terms:accept", body.dig("step", "event")

        post "/login", params: { event: "terms:accept", agree: false, team: "red" }, as: :json
        assert_equal "terms", JSON.parse(response.body)["prompt"]

        post "/login", params: { event: "terms:accept", agree: true, team: "red" }, as: :json
        assert JSON.parse(response.body)["settled"]
      end

      test "a login step goes where it is told, and nowhere when that place does not exist" do
        Masks.register_login_step "TermsStep", after: "password"
        keys = Login.states.map(&:key)

        assert_equal keys.index("password") + 1, keys.index("terms-step")

        Extensions.clear!
        Masks.register_login_step "TermsStep", before: "nothing"
        assert_match "there is none", assert_raises(Extensions::Invalid) { Login.states }.message

        assert_raises(Extensions::Invalid) { Masks.register_login_step "TermsStep", before: "consent", after: "password" }
      end

      test "a registered protocol signs people in, and keeps the rules of the protocol it extends" do
        assert_nil ProviderPreset.find("acme")
        Masks.register_protocol "acme", "AcmeFederation", name: "Acme ID"
        create_provider(protocol: "acme", subject_claim: "id", issuer: nil)

        actor = create_actor(nickname: "ada", email: "ada@acme.test")
        within { Connection.create!(provider: Provider.find_by!(key: "acme"), actor: actor, subject: "acme-upstream-access", connected_at: Time.current) }

        handoff = begin_sso
        get "/login/provider/acme/callback", params: { code: "upstream-code", state: handoff["state"] }

        assert_equal actor, signed_in_actor

        within do
          provider = Provider.find_by!(key: "acme")

          assert provider.oauth2?
          assert_includes Provider.signing_in, provider
          assert_not Provider.new(protocol: "acme", key: "bare", name: "Bare").valid?
          assert_includes Provider.new(protocol: "acme").tap(&:validate).errors.attribute_names, :userinfo_url
        end

        preset = ProviderPreset.find("acme")
        assert preset.custom?
        assert_equal "Acme ID", preset.protocol_name
        assert_equal "oauth2", preset.protocol_family
      end

      test "an unregistered protocol is refused" do
        within { assert_includes Provider.new(protocol: "acme").tap(&:validate).errors.attribute_names, :protocol }
      end
    end
  end
end
