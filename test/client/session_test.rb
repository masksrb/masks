require_relative "test_helper"

class SessionTest < ClientTest
  def session
    Masks::Client::Session.new(
      issuer: issuer.url, client_id: "app",
      redirect_uri: "https://app.test/callback", scope: %w[openid xixo:catalog:read]
    )
  end

  def test_the_authorization_url_carries_pkce_and_every_resource
    started = session.start(resource: [ "https://app.test/mcp", "https://app.test/api" ])
    query = URI.decode_www_form(URI.parse(started[:url]).query)

    assert_equal "code", query.assoc("response_type").last
    assert_equal "S256", query.assoc("code_challenge_method").last
    assert_equal [ "https://app.test/mcp", "https://app.test/api" ],
                 query.select { |name, _| name == "resource" }.map(&:last)
    refute_includes started[:url], started[:verifier]
  end

  def test_a_login_hint_travels_to_authorize_and_an_absent_one_sends_nothing
    hinted = URI.decode_www_form(URI.parse(session.start(login_hint: "bob")[:url]).query).to_h
    plain = URI.decode_www_form(URI.parse(session.start[:url]).query).to_h

    assert_equal "bob", hinted["login_hint"]
    refute plain.key?("login_hint")
  end

  def test_an_organization_named_travels_to_authorize_without_widening_the_scope
    query = URI.decode_www_form(URI.parse(session.start(organization: " acme ")[:url]).query)

    assert_equal "acme", query.assoc("organization").last
    assert_equal "openid xixo:catalog:read", query.assoc("scope").last

    assert_nil URI.decode_www_form(URI.parse(session.start(organization: "")[:url]).query).assoc("organization")
  end

  def test_a_nonce_travels_only_when_an_id_token_was_asked_for
    started = session.start
    query = URI.decode_www_form(URI.parse(started[:url]).query)

    assert_equal started[:nonce], query.assoc("nonce").last
    refute_nil started[:nonce]

    started = session.start(scope: %w[xixo:catalog:read])
    query = URI.decode_www_form(URI.parse(started[:url]).query)

    assert_nil started[:nonce]
    assert_nil query.assoc("nonce")
  end

  def test_a_service_asks_for_its_own_token_with_a_secret
    issuer.override("/token", { "access_token" => "at", "token_type" => "Bearer", "scope" => "xixo:catalog:read", "expires_in" => 60 })

    service = Masks::Client::Session.new(issuer: issuer.url, client_id: "indexer", client_secret: "shh")
    tokens = service.client_credentials(scope: "xixo:catalog:read", resource: "https://app.test/mcp")
    sent = issuer.last("/token")

    assert_equal "at", tokens.access_token
    assert_equal "client_credentials", sent[:body]["grant_type"]
    assert_equal "https://app.test/mcp", sent[:body]["resource"]
    assert_equal "Basic #{Base64.strict_encode64('indexer:shh')}", sent[:headers]["authorization"]
  end

  def test_an_app_asks_for_an_enrollment_token_for_a_machine
    issuer.override("/enrollments", { "initial_access_token" => "iat", "expires_in" => 900, "scope" => "xixo:agent" })

    service = Masks::Client::Session.new(issuer: issuer.url, client_id: "xixo", client_secret: "shh")
    enrollment = service.enroll(scope: "xixo:agent", name: "nas", expires_in: 900)
    sent = issuer.last("/enrollments")

    assert_equal "iat", enrollment.initial_access_token
    assert_equal [ "xixo:agent" ], enrollment.scopes
    assert_equal enrollment.obtained_at + 900, enrollment.expires_at
    assert_equal({ "client_id" => "xixo", "scope" => "xixo:agent", "client_name" => "nas", "expires_in" => "900" }, sent[:body])
    assert_equal "Basic #{Base64.strict_encode64('xixo:shh')}", sent[:headers]["authorization"]
  end

  def test_an_app_unenrolls_a_machine_it_enrolled
    issuer.override("/enrollments/machine-1", {})

    service = Masks::Client::Session.new(issuer: issuer.url, client_id: "xixo", client_secret: "shh")

    assert service.unenroll("machine-1")

    sent = issuer.last("/enrollments/machine-1")

    assert_equal "DELETE", sent[:method]
    assert_equal({ "client_id" => "xixo" }, sent[:body])
    assert_equal "Basic #{Base64.strict_encode64('xixo:shh')}", sent[:headers]["authorization"]
  end

  def test_unenrolling_a_machine_the_app_did_not_enroll_is_refused
    issuer.override("/enrollments/other", [ 404, { "error" => "invalid_request", "error_description" => "that client was not enrolled by this app" } ])

    error = assert_raises(Masks::Client::Refused) do
      Masks::Client::Session.new(issuer: issuer.url, client_id: "xixo", client_secret: "shh").unenroll("other")
    end

    assert_match(/not enrolled by this app/, error.message)
  end

  def test_an_enrollment_answered_without_a_token_is_refused
    issuer.override("/enrollments", { "error" => "invalid_request", "error_description" => "outside xixo:" })

    error = assert_raises(Masks::Client::Refused) do
      Masks::Client::Session.new(issuer: issuer.url, client_id: "xixo", client_secret: "shh").enroll(scope: "other:agent")
    end

    assert_match(/outside xixo:/, error.message)
  end

  def test_a_client_holding_a_private_key_signs_an_assertion_instead_of_sending_a_secret
    issuer.override("/token", { "access_token" => "at", "token_type" => "Bearer", "expires_in" => 60 })
    key = OpenSSL::PKey::EC.generate("prime256v1")

    service = Masks::Client::Session.new(issuer: issuer.url, client_id: "indexer", private_key: key.to_pem, key_id: "k-1")
    service.client_credentials
    service.client_credentials

    sent = issuer.last("/token")
    claims, header = JWT.decode(sent[:body]["client_assertion"], key, true, algorithms: [ "ES256" ])

    assert_nil sent[:headers]["authorization"]
    assert_equal Masks::Client::Session::ASSERTION_TYPE, sent[:body]["client_assertion_type"]
    assert_equal "k-1", header["kid"]
    assert_equal [ "indexer", "indexer", issuer.url ], claims.values_at("iss", "sub", "aud")
    assert_operator claims["exp"], :<=, Time.now.to_i + 60
  end

  def test_an_exchange_carries_an_id_token_and_an_actor_token_when_given
    issuer.override("/token", { "access_token" => "at", "token_type" => "Bearer", "expires_in" => 60 })

    session.exchange("the-id-token", subject_token_type: Masks::Client::Tokens::ID_TOKEN, actor_token: "the-agent")
    sent = issuer.last("/token")[:body]

    assert_equal Masks::Client::Tokens::ID_TOKEN, sent["subject_token_type"]
    assert_equal "the-agent", sent["actor_token"]
    assert_equal Masks::Client::Tokens::ACCESS_TOKEN, sent["actor_token_type"]
  end

  def test_a_secret_and_a_private_key_together_are_refused
    assert_raises(ArgumentError) do
      Masks::Client::Session.new(issuer: issuer.url, client_id: "x", client_secret: "s",
                                 private_key: OpenSSL::PKey::EC.generate("prime256v1"))
    end
  end

  def test_a_token_response_without_an_access_token_is_refused
    issuer.override("/token", { "token_type" => "Bearer", "expires_in" => 3600 })

    error = assert_raises(Masks::Client::Refused) do
      session.complete(code: "abc", verifier: "v")
    end

    assert_equal "invalid_token_response", error.code
  end

  def test_an_error_body_answered_with_200_is_still_refused
    issuer.override("/token", { "error" => "invalid_grant",
                                "error_description" => "that code expired" })

    error = assert_raises(Masks::Client::Refused) { session.complete(code: "abc", verifier: "v") }

    assert_equal "invalid_grant", error.code
    assert_equal "that code expired", error.description
  end

  def test_a_granted_response_becomes_tokens
    issuer.override("/token", { "access_token" => "at", "token_type" => "Bearer",
                                "scope" => "openid xixo:catalog:read", "expires_in" => 3600 })

    tokens = session.complete(code: "abc", verifier: "v")

    assert_equal "at", tokens.access_token
    assert_equal %w[openid xixo:catalog:read], tokens.scopes
    assert_equal "Bearer at", tokens.authorization
    refute tokens.expired?
  end

  def test_a_session_transfer_token_rides_on_the_authorization_request
    url = session.start(session_transfer_token: "from-the-app")[:url]

    assert_equal "from-the-app", URI.decode_www_form(URI.parse(url).query).to_h["session_transfer_token"]
    assert_nil URI.decode_www_form(URI.parse(session.start[:url]).query).to_h["session_transfer_token"]
  end

  def test_a_sign_in_older_than_the_max_age_asked_for_is_refused
    now = Time.now.to_i

    assert_equal 300, session.start(max_age: 300)[:max_age]
    assert_nil session.start[:max_age]

    { "just now" => now, "an hour ago" => now - 3600, "never said" => nil }.each do |name, signed_in_at|
      claims = { "iss" => issuer.url, "sub" => "ada", "aud" => "app", "exp" => now + 300, "iat" => now }
      claims["auth_time"] = signed_in_at if signed_in_at
      issuer.override("/token", { "access_token" => "at", "token_type" => "Bearer", "expires_in" => 3600,
                                  "scope" => "openid", "id_token" => issuer.sign(claims) })
      tokens = session.complete(code: "abc", verifier: "v")

      if name == "just now"
        assert_equal "ada", session.identity(tokens, max_age: 300)["sub"]
        assert_equal "ada", session.identity(tokens)["sub"]
      else
        error = assert_raises(Masks::Client::InvalidToken, name) { session.identity(tokens, max_age: 300) }

        assert_includes error.message, "max_age"
        assert_equal "ada", session.identity(tokens)["sub"], "without max_age the sign-in is taken as it is"
      end
    end
  end

  def test_introspection_answers_a_claims_object_rather_than_a_hash
    issuer.override("/introspect", {
                      "active" => true, "scope" => "xixo:catalog:read", "sub" => "ada",
                      "client_id" => "app", "username" => "owner", "token_type" => "Bearer",
                      "exp" => Time.now.to_i + 60, "aud" => [ "https://app.test/mcp" ]
                    })

    found = session.introspect("some-token", hint: "access_token")

    assert found.active?
    assert_equal "ada", found.subject
    assert_equal "owner", found.nickname
    assert_equal "Bearer", found.token_type
    assert_equal [ "xixo:catalog:read" ], found.scopes
    assert found.permits?("xixo:catalog:read")
    assert_equal "access_token", issuer.last("/introspect")[:body]["token_type_hint"]
  end

  def test_introspection_answers_the_organization_and_refuses_it_once_inactive
    organization = { "id" => "o-1", "key" => "acme", "name" => "Acme", "role" => "owner" }

    issuer.override("/introspect", { "active" => true, "sub" => "ada", "org" => organization })

    assert_equal "acme", session.introspect("live").member!("owner").key

    issuer.override("/introspect", { "active" => false, "org" => organization })

    assert_raises(Masks::Client::InvalidToken) { session.introspect("revoked").member!("owner") }
  end

  def test_an_inactive_token_permits_nothing_however_wide_its_scope_reads
    issuer.override("/introspect", { "active" => false, "scope" => "xixo:catalog:read" })

    found = session.introspect("revoked")

    refute found.active?
    refute found.permits?("xixo:catalog:read")

    error = assert_raises(Masks::Client::InvalidToken) { found.permit!("xixo:catalog:read") }

    assert_match(/not active/, error.message)
  end

  def test_an_issuer_publishing_no_introspection_endpoint_is_refused_rather_than_guessed
    issuer.override("/.well-known/openid-configuration",
                    issuer.discovery.except("introspection_endpoint"))

    error = assert_raises(Masks::Client::Refused) { session.introspect("whatever") }

    assert_match(/introspection_endpoint/, error.message)
  end
end

class SignupSessionTest < ClientTest
  def session
    issuer.add("app", secret: "s3cret")

    Masks::Client::Session.new(
      issuer: issuer.url, client_id: "app", client_secret: "s3cret",
      redirect_uri: "https://app.test/callback", scope: %w[openid profile email]
    )
  end

  def test_sign_up_posts_the_fields_with_the_client_credentials_and_reads_the_answer
    signup = session.sign_up(email: "grace@example.com", name: "Grace", password: "a-long-enough-password")

    sent = issuer.last("/signup")
    assert_equal "app", sent[:body]["client_id"]
    assert_equal "grace@example.com", sent[:body]["email"]
    assert_equal "Grace", sent[:body]["name"]
    assert_equal "true", sent[:body]["sign_in"]
    refute sent[:body].key?("nickname")
    assert_match(/\ABasic /, sent[:headers]["authorization"])

    assert signup.active?
    assert_equal "grace", signup.subject
    assert_equal "grace@example.com", signup.actor["email"]
    refute_nil signup.session_transfer_token
    assert_equal 60, signup.expires_in
  end

  def test_the_transfer_token_signs_that_person_in_at_the_fake
    signup = session.sign_up(email: "grace@example.com", password: "a-long-enough-password")
    started = session.start(session_transfer_token: signup.session_transfer_token)

    landed = Net::HTTP.get_response(URI(started[:url]))
    code = URI.decode_www_form(URI.parse(landed["Location"]).query).to_h["code"]
    tokens = session.complete(code: code, verifier: started[:verifier])

    assert_equal "grace", JWT.decode(tokens.access_token, nil, false).first["sub"]
  end

  def test_without_a_password_the_person_is_invited_and_without_sign_in_no_token_comes_back
    signup = session.sign_up(email: "grace@example.com", sign_in: false)

    assert signup.invited?
    assert_nil signup.session_transfer_token
    refute issuer.last("/signup")[:body].key?("sign_in")
  end

  def test_a_refusal_names_each_field
    session.sign_up(email: "grace@example.com", password: "a-long-enough-password")

    refused = assert_raises(Masks::Client::Refused) do
      session.sign_up(email: "grace@example.com", password: "short")
    end

    assert_equal "invalid_request", refused.code
    assert_equal 400, refused.status
    assert refused.refused?("taken-email", field: :email)
    assert refused.refused?("short-password", field: :password)
    refute refused.refused?("missing-identifier")
    assert_equal 2, refused.refusals.size
  end

  def test_found_organization_posts_the_key_and_owner_with_the_client_credentials
    grace
    founded = session.found_organization(key: "acme", name: "Acme", owner: "grace")

    sent = issuer.last("/organizations")
    assert_equal({ "client_id" => "app", "key" => "acme", "owner" => "grace", "name" => "Acme" }, sent[:body])
    assert_match(/\ABasic /, sent[:headers]["authorization"])
    assert_equal [ "acme", "Acme", "grace" ], [ founded.key, founded.name, founded.owner ]
  end

  def test_a_key_the_fake_already_holds_is_refused
    grace
    session.found_organization(key: "acme", owner: "grace")

    refused = assert_raises(Masks::Client::Refused) { session.found_organization(key: "acme", owner: "grace") }

    assert refused.refused?("taken-key", field: :key)
  end

  def test_an_owner_the_fake_does_not_know_is_refused
    refused = assert_raises(Masks::Client::Refused) { session.found_organization(key: "acme", owner: "nobody") }

    assert refused.refused?("unknown-owner", field: :owner)
  end

  def grace
    session.sign_up(email: "grace@example.com", password: "a-long-enough-password")
  end

  def test_an_answer_without_an_organization_is_refused
    issuer.override("/organizations", { "owner" => "grace" })

    refused = assert_raises(Masks::Client::Refused) { session.found_organization(key: "acme", owner: "grace") }

    assert_equal "invalid_organization_response", refused.code
  end

  def test_an_answer_without_an_actor_is_refused
    issuer.override("/signup", { "status" => "active" })

    refused = assert_raises(Masks::Client::Refused) { session.sign_up(email: "grace@example.com") }

    assert_equal "invalid_signup_response", refused.code
  end
end
