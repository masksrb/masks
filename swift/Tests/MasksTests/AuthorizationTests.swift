import Foundation
import Testing
@testable import Masks

@Suite struct AuthorizationTests {
    let redirect = URL(string: "app://oauth/callback")!

    func registering(_ fake: Fake) {
        fake.on("POST", "/register") { request in
            let asked = Fake.json(request)
            return (201, ["client_id": "client-1", "registration_access_token": "reg-1",
                          "registration_client_uri": "https://masks.example.com/register/client-1",
                          "redirect_uris": asked["redirect_uris"] ?? [], "token_endpoint_auth_method": "none"])
        }
    }

    @Test func connectingRegistersAPublicNativeClientAndBuildsTheAuthorizationUrl() async throws {
        let fake = Fake()
        registering(fake)
        let vault = MemoryVault()

        let pending = try await Authorization(transport: fake, vault: vault).connect(
            issuer: fake.issuer, clientName: "Catalog on iPhone", redirectURI: redirect,
            scopes: ["openid", "offline_access", "app:read"], resource: URL(string: "https://app.example.com/api"))

        let registered = Fake.json(fake.requests(to: "/register")[0])
        #expect(registered["token_endpoint_auth_method"] as? String == "none")
        #expect(registered["application_type"] as? String == "native")
        #expect(registered["redirect_uris"] as? [String] == ["app://oauth/callback"])
        #expect(registered["grant_types"] as? [String] == ["authorization_code", "refresh_token"])
        #expect(registered["scope"] as? String == "openid offline_access app:read")
        #expect(registered["client_name"] as? String == "Catalog on iPhone")

        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: pending.url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
        #expect(pending.url.absoluteString.hasPrefix("https://masks.example.com/authorize?"))
        #expect(items["response_type"] == "code")
        #expect(items["client_id"] == "client-1")
        #expect(items["redirect_uri"] == "app://oauth/callback")
        #expect(items["scope"] == "openid offline_access app:read")
        #expect(items["state"] == pending.state)
        #expect(items["nonce"] == pending.nonce)
        #expect(items["code_challenge"] == pending.pkce.challenge)
        #expect(items["code_challenge_method"] == "S256")
        #expect(items["resource"] == "https://app.example.com/api")
    }

    @Test func registrationNeedsARegistrationEndpoint() async {
        let fake = Fake()
        var metadata = fake.metadata
        metadata["registration_endpoint"] = nil
        fake.on("GET", "/.well-known/openid-configuration") { _ in (200, metadata) }

        await #expect(throws: MasksError.self) {
            try await Authorization(transport: fake, vault: MemoryVault()).connect(
                issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        }
        #expect(fake.requests(to: "/register").isEmpty)
    }

    @Test func aRefusedRegistrationSaysWhy() async {
        let fake = Fake()
        fake.on("POST", "/register") { _ in
            (400, ["error": "invalid_client_metadata", "error_description": "this client may not request app:write"])
        }

        await #expect(throws: MasksError.registrationRefused("this client may not request app:write (invalid_client_metadata)")) {
            try await Authorization(transport: fake, vault: MemoryVault()).connect(
                issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["app:write"])
        }
    }

    @Test func finishingExchangesTheCodeWithTheVerifierAndStoresTheAccount() async throws {
        let fake = Fake()
        registering(fake)
        let vault = MemoryVault()
        let authorization = Authorization(transport: fake, vault: vault)
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect,
                                                      scopes: ["openid", "offline_access"], resource: URL(string: "https://app.example.com/api"))
        let nonce = pending.nonce
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-1", "refresh_token": "refresh-1", "expires_in": 900, "scope": "openid offline_access",
                   "id_token": Fake.idToken(["sub": "ada", "name": "Ada Lovelace", "email": "ada@example.com", "nonce": nonce])])
        }

        let account = try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)

        let exchanged = Fake.form(fake.requests(to: "/token")[0])
        #expect(exchanged["grant_type"] == "authorization_code")
        #expect(exchanged["code"] == "code-1")
        #expect(exchanged["code_verifier"] == pending.pkce.verifier)
        #expect(exchanged["client_id"] == "client-1")
        #expect(exchanged["redirect_uri"] == "app://oauth/callback")
        #expect(exchanged["resource"] == "https://app.example.com/api")
        #expect(exchanged["client_secret"] == nil)

        #expect(account.tokens.accessToken == "access-1")
        #expect(account.tokens.refreshToken == "refresh-1")
        #expect(account.tokens.expires(within: 1000))
        #expect(!account.tokens.expires(within: 800))
        #expect(account.person?.shown == "Ada Lovelace")
        #expect(account.person?.email == "ada@example.com")
        #expect(try Account.stored(in: vault) == account)
    }

    @Test func aCallbackWithTheWrongStateIsRefusedAndTheClientIsUnregistered() async throws {
        let fake = Fake()
        registering(fake)
        fake.on("DELETE", "/register/client-1") { _ in (204, Data()) }
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])

        await #expect(throws: MasksError.stateMismatch) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=someone-elses")!)
        }

        #expect(fake.requests(to: "/token").isEmpty)
        let deleted = fake.requests(to: "/register/client-1")
        #expect(deleted.count == 1)
        #expect(deleted[0].value(forHTTPHeaderField: "Authorization") == "Bearer reg-1")
    }

    @Test func anErrorInTheCallbackIsReported() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])

        await #expect(throws: MasksError.signInRefused("the person declined")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?error=access_denied&error_description=the%20person%20declined&state=\(pending.state)&iss=https://masks.example.com")!)
        }
    }

    @Test func anIdTokenWithAnotherNonceIsRefused() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-1", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada", "nonce": "replayed"])])
        }

        await #expect(throws: MasksError.failure("id_token_other_sign_in")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)
        }
    }

    @Test func aRefusedExchangeSaysWhy() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        fake.on("POST", "/token") { _ in (400, ["error": "invalid_grant", "error_description": "that code was used already"]) }

        await #expect(throws: MasksError.tokenRefused("that code was used already (invalid_grant)")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)
        }
    }

    func exchanging(_ fake: Fake, _ claims: @escaping @Sendable (String) -> [String: Any]) {
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-1", "expires_in": 900, "id_token": Fake.idToken(claims("access-1"))])
        }
    }

    @Test func anIdTokenSignedByAnotherKeyIsRefusedAndTheClientIsUnregistered() async throws {
        let fake = Fake()
        registering(fake)
        fake.on("DELETE", "/register/client-1") { _ in (204, Data()) }
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        let nonce = pending.nonce
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-1", "expires_in": 900,
                   "id_token": Fake.idToken(["sub": "ada", "nonce": nonce], key: "unpublished")])
        }

        await #expect(throws: MasksError.failure("not_signed_by", "https://masks.example.com")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)
        }
        #expect(fake.requests(to: "/register/client-1").count == 1)
    }

    @Test func aCallbackFromAnotherIssuerIsRefusedBeforeTheExchange() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])

        await #expect(throws: MasksError.otherIssuer(expected: fake.issuer, found: "https://evil.example.com")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://evil.example.com")!)
        }
        await #expect(throws: MasksError.otherIssuer(expected: fake.issuer, found: "nobody")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)")!)
        }
        #expect(fake.requests(to: "/token").isEmpty)
    }

    @Test func aLoginHintTravelsToTheAuthorizeEndpoint() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect,
                                                      scopes: ["openid"], loginHint: "ada")
        let items = URLComponents(url: pending.url, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(items.first { $0.name == "login_hint" }?.value == "ada")

        let plain = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        let without = URLComponents(url: plain.url, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(without.first { $0.name == "login_hint" } == nil)
    }

    @Test func aSignInOlderThanMaxAgeIsRefused() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect,
                                                      scopes: ["openid"], maxAge: 300)
        let nonce = pending.nonce
        let items = URLComponents(url: pending.url, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(items.first { $0.name == "max_age" }?.value == "300")
        exchanging(fake) { _ in ["sub": "ada", "nonce": nonce, "auth_time": Int(Date.now.timeIntervalSince1970) - 3600] }

        await #expect(throws: MasksError.failure("too_old")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)
        }
    }

    @Test func anOpenidSignInWithoutAnIdTokenIsRefused() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-1", "expires_in": 900]) }

        await #expect(throws: MasksError.failure("no_id_token")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)
        }
    }

    @Test func anIdTokenWithATimeThatIsNotANumberIsRefused() async throws {
        let fake = Fake()
        registering(fake)
        let authorization = Authorization(transport: fake, vault: MemoryVault())
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "Catalog", redirectURI: redirect, scopes: ["openid"])
        let nonce = pending.nonce
        exchanging(fake) { _ in ["sub": "ada", "nonce": nonce, "exp": "never"] }

        await #expect(throws: MasksError.failure("missing_claims", "exp")) {
            try await authorization.finish(pending, callback: URL(string: "app://oauth/callback?code=code-1&state=\(pending.state)&iss=https://masks.example.com")!)
        }
    }
}
