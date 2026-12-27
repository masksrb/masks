require_relative "test_helper"

class EngineModeTest
  setup { host! "app.test" }

  test "discovery under a path names an issuer that includes the path" do
    get "/auth/.well-known/openid-configuration"

    assert_response :success
    discovery = JSON.parse(response.body)
    assert_equal "http://app.test/auth", discovery["issuer"]
    assert_equal "http://app.test/auth/authorize", discovery["authorization_endpoint"]
    assert_equal "http://app.test/auth/token", discovery["token_endpoint"]
    assert_equal "http://app.test/auth/.well-known/jwks.json", discovery["jwks_uri"]
  end

  test "discovery under a path also answers at the root, with the path after the document" do
    %w[openid-configuration oauth-authorization-server].each do |document|
      get "/.well-known/#{document}/auth"

      assert_response :success, document
      assert_equal "http://app.test/auth", JSON.parse(response.body)["issuer"]
      assert_equal "http://app.test/auth/token", JSON.parse(response.body)["token_endpoint"]
    end
  end

  test "root discovery is drawn before the host's own routes, and only for a path masks is mounted at" do
    get "/.well-known/openid-configuration/auth", headers: { "Accept" => "text/html,*/*" }

    assert_response :success
    assert_equal "http://app.test/auth", JSON.parse(response.body)["issuer"]

    get "/.well-known/openid-configuration/auth/", headers: { "Accept" => "application/json" }

    assert_response :success
    assert_equal "http://app.test/auth", JSON.parse(response.body)["issuer"]

    assert_raises(ActionController::RoutingError) do
      get "/.well-known/openid-configuration/elsewhere", headers: { "Accept" => "application/json" }
    end
  end

  test "root discovery for a mount limited to one host is answered on that host only" do
    host! "partner.app.test"
    get "/.well-known/openid-configuration/sso"

    assert_response :success
    assert_equal "http://partner.app.test/sso", JSON.parse(response.body)["issuer"]

    host! "app.test"

    assert_raises(ActionController::RoutingError) do
      get "/.well-known/openid-configuration/sso", headers: { "Accept" => "application/json" }
    end
  end

  test "discovery on a subdomain names an issuer with no path" do
    host! "auth.app.test"

    get "/.well-known/openid-configuration"

    assert_response :success
    assert_equal "http://auth.app.test", JSON.parse(response.body)["issuer"]
  end

  test "the host's own connections never carry a tenant, only the provider's do" do
    actor = create_actor

    if Masks::Server::Dialect.sqlite?
      assert_not Masks::Server::SQLite.guards?(ActiveRecord::Base.connection), "masks guards the host app's database"
      assert_empty ActiveRecord::Base.connection.select_values("SELECT name FROM sqlite_master WHERE type = 'trigger'")
      assert_empty Masks::Server::SQLite.unguarded(Masks::Server::ApplicationRecord.connection)
    elsif Masks::Server::Dialect.mysql?
      assert_not Masks::Server::MySQL.guards?(ActiveRecord::Base.connection), "masks guards the host app's database"
      assert_empty ActiveRecord::Base.connection.select_values("SELECT TRIGGER_NAME FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE()")
      assert_empty Masks::Server::MySQL.unguarded(Masks::Server::ApplicationRecord.connection)
      assert_nil ActiveRecord::Base.connection.select_value("SELECT #{Masks::Server::MySQL::TENANT}"),
                 "the checkout hook named a tenant on the host app's pool"
      assert_equal tenant.id, Masks::Server::Tenancy.switch(tenant) {
        Masks::Server::ApplicationRecord.connection.select_value("SELECT #{Masks::Server::MySQL::TENANT}")
      }
    else
      assert_nil ActiveRecord::Base.connection.select_value("SELECT current_setting('masks.tenant_id', true)"),
                 "the checkout hook named a tenant on the host app's pool"
      assert_equal tenant.id.to_s, Masks::Server::Tenancy.switch(tenant) {
        Masks::Server::ApplicationRecord.connection.select_value("SELECT current_setting('masks.tenant_id', true)")
      }
    end
    assert_equal actor.id, Masks::Server::Tenancy.switch(tenant) { Masks::Server::Actor.find(actor.id).id }
  end

  test "a host page sends a stranger to the provider's sign-in, and back" do
    get "/dashboard"

    assert_redirected_to "/auth/login?return_to=%2Fdashboard"
  end

  test "the host reads the signed-in account straight from the provider's session" do
    actor = create_actor

    get "/auth/login", params: { return_to: "/dashboard" }
    body = sign_in(actor)

    assert body["settled"], body.inspect

    get "/dashboard"

    assert_response :success
    assert_equal actor.nickname, response.body
  end

  test "signing in returns to the host path the sign-in was started from" do
    actor = create_actor

    get "/auth/login", params: { return_to: "/dashboard" }
    body = sign_in(actor)

    assert_equal "/dashboard", body["redirectTo"]
  end

  test "the provider's own forms refuse a post without the form's token, whatever the host's defaults" do
    actor = create_actor

    get "/auth/login"
    sign_in(actor)

    held = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    assert_raises(ActionController::InvalidAuthenticityToken) do
      patch "/auth/account/password", params: { current_password: "password", password: "another long one" }
    end
  ensure
    ActionController::Base.allow_forgery_protection = held
  end

  test "a return address on another site is ignored" do
    actor = create_actor

    get "/auth/login", params: { return_to: "//evil.example/steal" }
    body = sign_in(actor)

    assert_not_includes body["redirectTo"].to_s, "evil.example"
  end

  test "the provider's session and the host's live in separate cookies" do
    post "/note", params: { note: "kept" }
    actor = create_actor
    sign_in(actor)

    assert cookies["_masks_session"].present?
    assert cookies["_host_session"].present?

    get "/note"

    assert_equal "kept", response.body, "signing in to masks must not reset the host's session"
  end

  test "the host's secret cannot read the provider's session cookie" do
    actor = create_actor
    sign_in(actor)

    host_jar = ActionDispatch::Request.new(
      Rails.application.env_config.merge("HTTP_COOKIE" => "masks_session=#{cookies['masks_session']}")
    ).cookie_jar

    assert_nil host_jar.encrypted[:masks_session]
  end

  test "the host's jobs are its own, and enqueue outside any tenant" do
    assert_nothing_raised { HostJob.perform_later }
    assert_not HostJob < Masks::Server::Tenancy::Job
  end

  test "the provider's encrypted columns use the engine's own key" do
    scheme = Masks::Server::Actor.type_for_attribute(:otp_secret).scheme

    assert_same Masks::Server.key_provider, scheme.key_provider
    assert_kind_of Masks::Server::TenantKeyProvider, scheme.key_provider
    assert_kind_of ActiveRecord::Encryption::KeyProvider, scheme.key_provider.shared
  end

  test "the provider encrypts each tenant's columns under that tenant's key in engine mode too" do
    scheme = Masks::Server::Actor.type_for_attribute(:otp_secret)
    ciphertext = Masks::Server::Tenancy.switch(tenant) { scheme.serialize("JBSWY3DPEHPK3PXP") }

    assert_equal "JBSWY3DPEHPK3PXP", Masks::Server::Tenancy.switch(tenant) { scheme.deserialize(ciphertext) }
    assert_raises(ActiveRecord::Encryption::Errors::Decryption) do
      ActiveRecord::Encryption.encryptor.decrypt(ciphertext, key_provider: Masks::Server.key_provider.shared)
    end
  end

  test "the provider runs on a database of its own" do
    assert_equal "masks_host_masks_test", File.basename(Masks::Server::Tenant.connection_db_config.database, ".sqlite3")
    assert_equal "masks_host_test", File.basename(ActiveRecord::Base.connection_db_config.database, ".sqlite3")
  end
end

class EngineModeTest
  test "a browser in a language Rails knows and masks does not is answered in words" do
    assert_includes I18n.available_locales, :"en-US"

    [ "en-US,en;q=0.9", "it-IT,it;q=0.9", "pt-BR" ].each do |header|
      get "/auth/login", headers: { "Accept-Language" => header }

      assert_response :success
      assert_equal "en", response.headers["Content-Language"], header
      assert_no_match(/translation.missing/i, response.body, header)
    end
  end

  test "a masked path sends a signed-out visitor to sign in and back" do
    get "/private"

    assert_response :redirect
    assert_equal "http://app.test/auth/login?return_to=%2Fprivate", response.location

    get "/private/deeper"

    assert_response :redirect
    assert_equal "http://app.test/auth/login?return_to=%2Fprivate%2Fdeeper", response.location
  end

  test "a masked path matches whole segments, and * stands for one of them" do
    get "/privateer"

    assert_response :success

    get "/reports/7/edit"

    assert_response :redirect
    assert_equal "http://app.test/auth/login?return_to=%2Freports%2F7%2Fedit", response.location
  end

  test "a masked path lets a signed-in person through, and the controller sees them" do
    actor = create_actor
    sign_in(actor)

    get "/private"

    assert_response :success
    assert_equal actor.nickname, response.body
  end

test "an actor placed in the request environment passes a masked path, as a test signs one in" do
  actor = create_actor

  get "/private", env: { "masks.actor" => actor }

  assert_response :success
  assert_equal actor.nickname, response.body
end

  test "a masked path with a scope refuses a signed-in person who does not hold it" do
    actor = create_actor
    sign_in(actor)

    get "/staff"

    assert_response :forbidden
    assert_equal "Insufficient scope.", response.body

    get "/staff", headers: { "Accept" => "application/json" }

    assert_response :forbidden
  end

  test "a masked path with a scope lets a person who holds it through" do
    actor = create_actor
    Masks::Server::Tenancy.switch(tenant) { actor.update!(scopes: "reports") }
    sign_in(actor)

    get "/staff"

    assert_response :success
    assert_equal actor.nickname, response.body

    get "/staff", env: { "masks.actor" => create_actor }

    assert_response :forbidden
  end

  test "a path under two masks needs the scopes of both, whichever comes first" do
    actor = create_actor
    sign_in(actor)

    { "reports" => :forbidden, "billing" => :forbidden, "reports billing" => :success }.each do |scopes, status|
      Masks::Server::Tenancy.switch(tenant) { actor.update!(scopes: scopes) }

      get "/staff/billing"

      assert_response status, scopes
    end
  end

  test "a token path under a session path takes a token, and a session does not pass it" do
    actor = create_actor
    token = mint(actor, scopes: "openid read")

    get "/private/api", headers: { "Authorization" => "Bearer #{token.jwt}" }
    assert_response :success

    sign_in(actor)

    get "/private/api"
    assert_response :unauthorized
  end

  test "the deepest mask says what a path wants, and a named segment goes before a star" do
    wants = lambda do |path, *masks|
      rules = masks.map { |pattern, policy| Masks::Routes::Rule.build([ pattern ], policy: policy, scope: nil) }
      Masks::Routes::Rule.stack(rules, path)&.policy
    end

    assert_equal "api", wants.call("/api/things", [ "/", nil ], [ "/api", "api" ])
    assert_equal "api", wants.call("/api/things", [ "/api", "api" ], [ "/", nil ])
    assert_nil wants.call("/api/docs", [ "/api/*", "api" ], [ "/api/docs", nil ])
    assert_equal "api", wants.call("/api", [ "/api", "api" ], [ "/api", nil ])
    assert_nil wants.call("/elsewhere", [ "/api", "api" ])
  end

  test "a masked path covers the same path with a format" do
    get "/private.json"
    assert_response :redirect

    get "/api.json"
    assert_response :unauthorized

    get "/staff/billing.json", env: { "masks.actor" => create_actor }
    assert_response :forbidden
  end

  test "a controller's mask sends a page to sign in, and answers any other request with 401" do
    get "/dashboard"
    assert_redirected_to "http://app.test/auth/login?return_to=%2Fdashboard"

    get "/dashboard", headers: { "Accept" => "application/json" }
    assert_response :unauthorized
    assert_equal "Sign in first.", response.body

    get "/dashboard", xhr: true
    assert_response :unauthorized

    post "/dashboard"
    assert_response :unauthorized
  end

  test "a request that does not want a page gets 401 instead of a redirect" do
    get "/private", headers: { "Accept" => "application/json" }

    assert_response :unauthorized

    post "/private"

    assert_response :unauthorized
  end

  test "a mask over masks' own mount is ignored" do
    get "/auth/login"

    assert_response :success
  end

  test "the health check and the metrics answer under the mount" do
    get "/auth/up"
    assert_response :success
    assert_match(/\Aup/, response.body)

    get "/auth/up/jobs"
    assert_response :success
    assert_equal "no jobs run here", response.body

    get "/auth/metrics"
    assert_response :not_found

    held = ENV["MASKS_METRICS_TOKEN"]
    ENV["MASKS_METRICS_TOKEN"] = "a-long-metrics-token-for-tests"

    get "/auth/metrics"
    assert_response :unauthorized

    get "/auth/metrics", headers: { "Authorization" => "Bearer a-long-metrics-token-for-tests" }
    assert_response :success
    assert_match %(masks_actors{tenant="app"}), response.body
    assert_match "masks_request_seconds_bucket", response.body
  ensure
    held ? ENV["MASKS_METRICS_TOKEN"] = held : ENV.delete("MASKS_METRICS_TOKEN")
  end

  test "a token-masked path wants a live access token from the masks mounted here" do
    get "/api/things"

    assert_response :unauthorized
    assert_equal %(Bearer realm="http://app.test/auth", error="invalid_token"), response.headers["WWW-Authenticate"]

    get "/api/things", headers: { "Authorization" => "Bearer not-a-token" }

    assert_response :unauthorized
  end

  test "a token with the scope gets through, and the controller sees the actor and the token" do
    actor = create_actor
    token = mint(actor, scopes: "openid read")

    get "/api/things", headers: { "Authorization" => "Bearer #{token.jwt}" }

    assert_response :success
    assert_equal({ "actor" => actor.nickname, "scopes" => "openid read" }, JSON.parse(response.body))
  end

  test "masks_scope? reads the token that passed, so a controller can ask for more than the route did" do
    actor = create_actor
    reading = mint(actor, scopes: "openid read")
    ordering = mint(actor, scopes: "openid read orders")

    get "/api/orders", headers: { "Authorization" => "Bearer #{reading.jwt}" }
    assert_response :forbidden

    get "/api/orders", headers: { "Authorization" => "Bearer #{ordering.jwt}" }
    assert_response :success
    assert_equal({ "orders" => [], "token" => true, "actor" => actor.nickname }, response.parsed_body)
  end

  test "a token without the scope is refused with insufficient_scope" do
    token = mint(create_actor, scopes: "openid")

    get "/api/things", headers: { "Authorization" => "Bearer #{token.jwt}" }

    assert_response :forbidden
    assert_match 'error="insufficient_scope"', response.headers["WWW-Authenticate"]
  end

  test "a masked path covers files the host serves from public/" do
    get "/masked/hello.txt"

    assert_response :redirect
    assert_equal "http://app.test/auth/login?return_to=%2Fmasked%2Fhello.txt", response.location

    sign_in(create_actor)
    get "/masked/hello.txt"

    assert_response :success
    assert_equal "kept behind the mask\n", response.body
  end

  test "a masked path is judged on the path the router and the file server act on" do
    %w[//api/things /x/../api/things /auth/../api/things /masks-public/../api/things /api%2Fthings /./api/things].each do |path|
      status, = Rails.application.call(Rack::MockRequest.env_for("http://app.test/api/things").merge("PATH_INFO" => path))

      assert_equal 401, status, path
    end

    %w[//masked/hello.txt /x/../masked/hello.txt /auth/../masked/hello.txt /masks-public/../masked/hello.txt /masked%2Fhello.txt].each do |path|
      status, headers, = Rails.application.call(Rack::MockRequest.env_for("http://app.test/masked/hello.txt").merge("PATH_INFO" => path))

      assert_equal 302, status, path
      assert_match %r{\Ahttp://app\.test/auth/login\?return_to=}, headers["location"], path
    end
  end

  test "a path that climbs out of a mask with .. still passes the mask the router is under" do
    up = "%2F%2E%2E"

    [ "/private/orders/1#{up * 4}", "/private/orders/1#{up * 3}%2Fauth%2Flogin", "/private/orders/1#{up * 3}%2Fmasks-assets%2Fx",
      "/private/files/a/../../../x", "/staff/orders/1#{up * 4}" ].each do |path|
      get path

      assert_response :redirect, path
      assert_match %r{\Ahttp://app\.test/auth/login\?}, response.location, path
    end

    get "/api/orders/7#{up * 4}"

    assert_response :unauthorized
    assert_match 'error="invalid_token"', response.headers["WWW-Authenticate"]
  end

  test "a path that reads as a session mask and as a token mask is refused" do
    sign_in create_actor

    get "/private/orders/1#{'%2F%2E%2E' * 3}%2Fapi%2Fthings"

    assert_response :bad_request
  end

  test "every mask in a controller and its parents counts" do
    %w[/stacked/first /stacked/second /stacked_child/first /stacked_child/second /stacked_child/open].each do |path|
      get path

      assert_redirected_to "http://app.test/auth/login?return_to=#{CGI.escape(path)}", path
    end

    get "/stacked/open"

    assert_response :success

    sign_in create_actor
    get "/stacked_child/first"

    assert_equal "first", response.body
  end

  test "the provider reads a form's _method itself, for a host that has no middleware for it" do
    seen = nil
    isolation = Masks::Server::Isolation.new(->(env) { seen = env["REQUEST_METHOD"]; [ 200, {}, [] ] })

    isolation.call(Rack::MockRequest.env_for("/passkeys/1", method: "POST", params: { _method: "delete" }))

    assert_equal "DELETE", seen
  end

  test "a masked path under a relative URL root redirects within that root" do
    get "/private", env: { "SCRIPT_NAME" => "/shop" }

    assert_response :redirect
    assert_equal "http://app.test/shop/auth/login?return_to=%2Fshop%2Fprivate", response.location
  end

  test "mask / covers every path" do
    rule = Masks::Routes::Rule.build([ "/" ], policy: nil, scope: nil)

    assert rule.matches?("/")
    assert rule.matches?("/anything/at/all")
  end

  test "a token minted for another resource is refused, and one for this app is not" do
    actor = create_actor
    elsewhere = mint(actor, scopes: "openid read", audience: [ "https://files.example.com" ])

    get "/api/things", headers: { "Authorization" => "Bearer #{elsewhere.jwt}" }

    assert_response :unauthorized

    here = mint(actor, scopes: "openid read", audience: [ "https://files.example.com", "http://app.test" ])

    get "/api/things", headers: { "Authorization" => "Bearer #{here.jwt}" }

    assert_response :success
  end

  test "a token signed for another issuer is refused" do
    token = mint(create_actor, scopes: "openid read", origin: "http://elsewhere.test/auth")

    get "/api/things", headers: { "Authorization" => "Bearer #{token.jwt}" }

    assert_response :unauthorized
  end

  test "a mask that names a policy the tenant does not have refuses everyone, and the log says which" do
    log = StringIO.new
    Rails.logger.broadcast_to(written = ActiveSupport::Logger.new(log))
    sign_in create_actor

    get "/nowhere"

    assert_response :forbidden
    assert_match 'names the sign-in policy "nowhere"', log.string

    get "/nowhere", headers: { "Authorization" => "Bearer #{mint(create_actor, scopes: 'openid').jwt}" }

    assert_response :forbidden
  ensure
    Rails.logger.stop_broadcasting_to(written)
  end

  test "an archived policy refuses like a missing one" do
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::SignInPolicy.find_by!(key: "either").update!(archived_at: Time.current) }
    sign_in create_actor

    get "/either"

    assert_response :forbidden
  ensure
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::SignInPolicy.find_by!(key: "either").update!(archived_at: nil) }
  end

  test "a policy that accepts both takes a token when one is presented, and a session otherwise" do
    actor = create_actor

    get "/either", headers: { "Accept" => "application/json" }
    assert_response :unauthorized

    get "/either", headers: { "Authorization" => "Bearer #{mint(actor, scopes: 'openid').jwt}" }
    assert_response :success
    assert_equal "openid", response.parsed_body["scopes"]

    get "/either", headers: { "Authorization" => "Bearer not-a-token" }
    assert_response :unauthorized

    sign_in(actor)

    get "/either"
    assert_response :success
    assert_equal({ "actor" => actor.nickname, "scopes" => nil }, response.parsed_body)
  end

  test "a policy that accepts sessions only does not read a token" do
    get "/vault", headers: { "Authorization" => "Bearer #{mint(create_actor, scopes: 'openid').jwt}", "Accept" => "application/json" }

    assert_response :unauthorized
    assert_nil response.headers["WWW-Authenticate"]
  end

  test "a session that falls short of a mask's policy is sent to sign in, and the sign-in asks for what is missing" do
    actor = create_actor
    sign_in(actor)

    get "/private"
    assert_response :success

    get "/vault"
    assert_redirected_to "http://app.test/auth/login?return_to=%2Fvault"

    get "/vault", headers: { "Accept" => "application/json" }
    assert_response :unauthorized

    get "/auth/login?return_to=%2Fvault"
    assert_response :success
  end

  test "a session with a second factor passes a mask whose policy requires one, until it outlives the policy" do
    barbara = Masks::Server::Tenancy.switch(tenant) { Masks::Server::Actor.find_by!(nickname: "barbara") }

    post "/auth/login", params: { event: "identify", identifier: "barbara" }, as: :json
    post "/auth/login", params: { event: "password", password: "shop-development" }, as: :json
    post "/auth/login", params: { event: "otp", code: ROTP::TOTP.new("JBSWY3DPEHPK3PXP").now }, as: :json
    assert_equal "settled", response.parsed_body["prompt"]

    get "/vault"
    assert_response :success
    assert_equal "barbara", response.body

    Masks::Server::Tenancy.switch(tenant) { barbara.sessions.update_all(authenticated_at: 2.hours.ago) }

    get "/vault"
    assert_redirected_to "http://app.test/auth/login?return_to=%2Fvault"

    get "/auth/login?return_to=%2Fvault"
    assert_response :success

    post "/auth/login", params: { event: "password", password: "shop-development" }, as: :json
    assert_not_equal "second-factor", response.parsed_body["prompt"], response.body

    travel 31.seconds do
      post "/auth/login", params: { event: "otp", code: ROTP::TOTP.new("JBSWY3DPEHPK3PXP").now }, as: :json if response.parsed_body["prompt"] != "settled"
      assert_equal "settled", response.parsed_body["prompt"], response.body
      assert_equal "/vault", response.parsed_body["redirectTo"]

      get "/vault"
      assert_response :success
    end
  end

  test "a sign-in started from a masked path follows that path's policy" do
    get "/vault"
    get response.location

    post "/auth/login", params: { event: "identify", identifier: "barbara" }, as: :json
    post "/auth/login", params: { event: "password", password: "shop-development" }, as: :json
    post "/auth/login", params: { event: "otp", code: ROTP::TOTP.new("JBSWY3DPEHPK3PXP").now }, as: :json
    assert_equal "settled", response.parsed_body["prompt"], response.body

    held = Masks::Server::Tenancy.switch(tenant) { Masks::Server::Session.order(:id).last }

    assert_in_delta 1.hour.from_now.to_f, held.expires_at.to_f, 60
  end

  test "a session idle past a mask's policy is ended, so the person signs in again" do
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::SignInPolicy.find_by!(key: "either").update!(session_idle_timeout: 600) }
    actor = create_actor
    sign_in(actor)

    get "/either"
    assert_response :success

    Masks::Server::Tenancy.switch(tenant) { actor.sessions.update_all(last_seen_at: 20.minutes.ago) }

    get "/either", headers: { "Accept" => "text/html" }
    assert_redirected_to "http://app.test/auth/login?return_to=%2Feither"

    get response.location
    assert_response :success

    get "/either", headers: { "Accept" => "text/html" }
    assert_response :redirect

    get "/private"
    assert_response :redirect

    get "/auth/login?return_to=%2Feither"
    assert_equal "settled", sign_in(actor)["prompt"]

    get "/either"
    assert_response :success
  ensure
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::SignInPolicy.find_by!(key: "either").update!(session_idle_timeout: nil) }
  end

  test "a visit to another page does not hide that a session sat idle past a mask's policy" do
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::SignInPolicy.find_by!(key: "either").update!(session_idle_timeout: 600) }
    actor = create_actor
    sign_in(actor)

    Masks::Server::Tenancy.switch(tenant) { actor.sessions.update_all(last_seen_at: 20.minutes.ago) }

    get "/private"
    assert_response :success

    get "/either", headers: { "Accept" => "text/html" }
    assert_redirected_to "http://app.test/auth/login?return_to=%2Feither"

    get response.location
    assert_equal "settled", sign_in(actor)["prompt"]

    get "/either"
    assert_response :success
  ensure
    Masks::Server::Tenancy.switch(tenant) { Masks::Server::SignInPolicy.find_by!(key: "either").update!(session_idle_timeout: nil) }
  end

  test "a session that does not record its first factor signs in again once, and then passes" do
    actor = create_actor
    sign_in(actor)
    Masks::Server::Tenancy.switch(tenant) { actor.sessions.update_all(first_factor: nil) }

    get "/either", headers: { "Accept" => "text/html" }
    assert_response :redirect

    get response.location
    assert_response :success

    post "/auth/login", params: { event: "password", password: PASSWORD }, as: :json
    assert_equal "settled", response.parsed_body["prompt"], response.body

    get "/either"
    assert_response :success
  end

  test "a path's policy is forgotten when a sign-in opens without that path" do
    get "/vault"
    get response.location
    assert_response :success

    get "/auth/login?return_to=%2Fprivate"
    actor = create_actor
    sign_in(actor)

    held = Masks::Server::Tenancy.switch(tenant) { actor.sessions.order(:id).last }

    assert_operator held.expires_at, :>, 1.day.from_now
  end

  test "a return path that reads as two policies names none" do
    request = ActionDispatch::Request.new("masks.script_name" => "")

    assert_equal "vault", Masks::Routes.policy_key_for(request, "/vault/deeper?x=1")
    assert_nil Masks::Routes.policy_key_for(request, "/private/x%2F..%2F..%2Fvault")
    assert_nil Masks::Routes.policy_key_for(request, "/private")
  end

  test "mask refuses a policy that is not a key" do
    assert_raises(ArgumentError) { Masks::Routes::Rule.build([ "/" ], policy: "Staff Only", scope: nil) }
    assert_raises(ArgumentError) { ActionDispatch::Routing::RouteSet.new.draw { mask "/x", with: :token } }
  end

  private

    def mint(actor, scopes:, origin: "http://app.test/auth", audience: [])
      Masks::Server::Tenancy.switch(tenant) do
        issuer = Masks::Server::Issuer.new(tenant, origin)
        Masks::Server::AccessToken.issue!(issuer: issuer, actor: actor, client: nil, scopes: scopes, audience: audience)
      end
    end

  test "where masks is not mounted, a mask answers 401 and the log names the client gem" do
    log = StringIO.new
    Rails.logger.broadcast_to(written = ActiveSupport::Logger.new(log))

    %w[/dashboard /private].each do |path|
      log.truncate(0)
      get path, env: { "masks.mounts" => [] }

      assert_response :unauthorized, path
      assert_equal "Sign in first.", response.body
      assert_match "masks is not mounted at app.test", log.string, path
      assert_match "masks-client gem", log.string, path
    end
  ensure
    Rails.logger.stop_broadcasting_to(written)
  end
end
