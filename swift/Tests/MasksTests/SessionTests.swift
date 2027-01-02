import Foundation
import Testing
@testable import Masks

@Suite struct SessionTests {
    let api = URL(string: "https://app.example.com/api/items")!

    @Test func aFreshTokenIsSentAsABearer() async throws {
        let fake = Fake()
        fake.on("GET", "/api/items", host: "app.example.com") { _ in (200, ["items": []]) }
        let session = Session(account: .example(), transport: fake, vault: MemoryVault())

        let (_, response) = try await session.send(URLRequest(url: api))

        #expect(response.statusCode == 200)
        #expect(fake.requests(to: "/api/items")[0].value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(fake.requests(to: "/token").isEmpty)
    }

    @Test func anExpiringTokenIsRefreshedFirstAndTheAccountIsStored() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "refresh_token": "refresh-2", "expires_in": 900]) }
        fake.on("GET", "/api/items", host: "app.example.com") { _ in (200, ["items": []]) }
        let session = Session(account: .example(expiresIn: 30), transport: fake, vault: vault)

        _ = try await session.send(URLRequest(url: api))

        let refreshed = Fake.form(fake.requests(to: "/token")[0])
        #expect(refreshed["grant_type"] == "refresh_token")
        #expect(refreshed["refresh_token"] == "refresh-1")
        #expect(refreshed["client_id"] == "client-1")
        #expect(refreshed["resource"] == "https://app.example.com/api")
        #expect(fake.requests(to: "/api/items")[0].value(forHTTPHeaderField: "Authorization") == "Bearer access-2")

        let stored = try Account.stored(in: vault)
        #expect(stored?.tokens.accessToken == "access-2")
        #expect(stored?.tokens.refreshToken == "refresh-2")
    }

    @Test func reachingAnotherAddressTradesTheRefreshTokenForATokenThere() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        let there = URL(string: "https://acme.app.example.com/api")!
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "refresh_token": "refresh-2", "expires_in": 900]) }
        let session = Session(account: .example(), transport: fake, vault: vault)
    
        try await session.reach(there)
    
        let sent = Fake.form(fake.requests(to: "/token")[0])
        #expect(sent["grant_type"] == "refresh_token")
        #expect(sent["refresh_token"] == "refresh-1")
        #expect(sent["resource"] == there.absoluteString)
        #expect(await session.account.resource == there)
        #expect(try Account.stored(in: vault)?.resource == there)
        #expect(try Account.stored(in: vault)?.tokens.accessToken == "access-2")
    }
    
    @Test func aRefusedReachKeepsTheSessionAndItsAddress() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        fake.on("POST", "/token") { _ in (400, ["error": "invalid_target", "error_description": "ada is not a member of Globex"]) }
        let session = Session(account: .example(), transport: fake, vault: vault)
    
        await #expect(throws: MasksError.self) { try await session.reach(URL(string: "https://globex.app.example.com/api")!) }
    
        #expect(await session.account.resource == URL(string: "https://app.example.com/api"))
        #expect(await session.account.tokens.refreshToken == "refresh-1")
        #expect(await session.account.tokens.accessToken == "access-1")
    }

    @Test func aRefreshKeepsTheOldRefreshTokenWhenNoneIsRotated() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "expires_in": 900]) }
        let session = Session(account: .example(expiresIn: 0), transport: fake, vault: MemoryVault())

        _ = try await session.accessToken()

        #expect(await session.account.tokens.refreshToken == "refresh-1")
    }

    @Test func aRefusedRequestIsRetriedOnceAfterARefresh() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "expires_in": 900]) }
        fake.on("GET", "/api/items", host: "app.example.com") { request in
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer access-2" { return (200, ["items": []]) }
            return (401, Data())
        }
        let session = Session(account: .example(), transport: fake, vault: MemoryVault())

        let (_, response) = try await session.send(URLRequest(url: api))

        #expect(response.statusCode == 200)
        #expect(fake.requests(to: "/api/items").count == 2)
        #expect(fake.requests(to: "/token").count == 1)
    }

    @Test func aRefreshTheIssuerRefusesSignsOut() async throws {
        let fake = Fake()
        let vault = MemoryVault(Data("something".utf8))
        fake.on("POST", "/token") { _ in (400, ["error": "invalid_grant", "error_description": "that refresh token was revoked"]) }
        let session = Session(account: .example(expiresIn: 0), transport: fake, vault: vault)

        await #expect(throws: MasksError.signedOut) {
            try await session.accessToken()
        }
        #expect(try vault.read() == nil)
    }

    @Test func aSecondRefusalAfterARefreshSignsOut() async throws {
        let fake = Fake()
        let vault = MemoryVault(Data("something".utf8))
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "expires_in": 900]) }
        fake.on("GET", "/api/items", host: "app.example.com") { _ in (401, Data()) }
        let session = Session(account: .example(), transport: fake, vault: vault)

        await #expect(throws: MasksError.signedOut) {
            try await session.send(URLRequest(url: api))
        }
        #expect(try vault.read() == nil)
    }

    @Test func withoutARefreshTokenAnExpiredSessionIsSignedOut() async {
        let fake = Fake()
        let session = Session(account: .example(expiresIn: 0, refreshToken: nil), transport: fake, vault: MemoryVault())

        await #expect(throws: MasksError.signedOut) {
            try await session.accessToken()
        }
        #expect(fake.requests(to: "/token").isEmpty)
    }

    @Test func concurrentCallersShareOneRefresh() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "expires_in": 900]) }
        let session = Session(account: .example(expiresIn: 0), transport: fake, vault: MemoryVault())

        async let first = session.accessToken()
        async let second = session.accessToken()
        async let third = session.accessToken()
        let tokens = try await [first, second, third]

        #expect(tokens == ["access-2", "access-2", "access-2"])
        #expect(fake.requests(to: "/token").count == 1)
    }

    @Test func tokensAnotherProcessStoredAreUsedInsteadOfRefreshing() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        fake.on("GET", "/api/items", host: "app.example.com") { _ in (200, ["items": []]) }
        let session = Session(account: .example(expiresIn: 30), transport: fake, vault: vault)
        var elsewhere = Account.example(expiresIn: 900)
        elsewhere.tokens.accessToken = "access-shared"
        elsewhere.tokens.refreshToken = "refresh-shared"
        try elsewhere.store(in: vault)

        _ = try await session.send(URLRequest(url: api))

        #expect(fake.requests(to: "/token").isEmpty)
        #expect(fake.requests(to: "/api/items")[0].value(forHTTPHeaderField: "Authorization") == "Bearer access-shared")
        #expect(await session.account.tokens.refreshToken == "refresh-shared")
    }

    @Test func signingOutRevokesUnregistersAndErases() async throws {
        let fake = Fake()
        let vault = MemoryVault(Data("something".utf8))
        fake.on("POST", "/revoke") { _ in (200, Data()) }
        fake.on("DELETE", "/register/client-1") { _ in (204, Data()) }
        let session = Session(account: .example(), transport: fake, vault: vault)

        await session.signOut()

        let revoked = Fake.form(fake.requests(to: "/revoke")[0])
        #expect(revoked["token"] == "refresh-1")
        #expect(revoked["token_type_hint"] == "refresh_token")
        #expect(revoked["client_id"] == "client-1")
        #expect(fake.requests(to: "/register/client-1")[0].value(forHTTPHeaderField: "Authorization") == "Bearer reg-1")
        #expect(try vault.read() == nil)
    }

    @Test func aSessionIsTransferredWithTheRefreshToken() async throws {
        let fake = Fake()
        fake.on("POST", "/session_transfer") { _ in (200, ["session_transfer_token": "transfer-1", "expires_in": 60]) }
        let session = Session(account: .example(), transport: fake, vault: MemoryVault())

        #expect(try await session.transferSession() == "transfer-1")

        let sent = Fake.form(fake.requests(to: "/session_transfer")[0])
        #expect(sent["refresh_token"] == "refresh-1")
        #expect(sent["client_id"] == "client-1")
    }

    @Test func aRefusedTransferKeepsTheSession() async throws {
        let fake = Fake()
        let vault = MemoryVault(Data("something".utf8))
        fake.on("POST", "/session_transfer") { _ in (400, ["error": "invalid_request", "error_description": "the sign-in that refresh_token came from has ended"]) }
        let session = Session(account: .example(), transport: fake, vault: vault)

        await #expect(throws: MasksError.self) { try await session.transferSession() }
        #expect(try vault.read() != nil)
    }

    @Test func aSessionIsRestoredFromTheVault() async throws {
        let vault = MemoryVault()
        try Account.example().store(in: vault)

        let session = Session.restore(transport: Fake(), vault: vault)

        #expect(await session?.account.client.clientId == "client-1")
        #expect(Session.restore(transport: Fake(), vault: MemoryVault()) == nil)
    }

    func signedIn(as subject: String, expiresIn: TimeInterval = 30) -> Account {
        var account = Account.example(expiresIn: expiresIn)
        account.person = Person(subject: subject, name: "Ada Lovelace")
        return account
    }

    @Test func aRefreshedIdTokenIsVerifiedAndUpdatesThePerson() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada", "name": "Ada King"])])
        }
        let session = Session(account: signedIn(as: "ada"), transport: fake, vault: MemoryVault())

        #expect(try await session.accessToken() == "access-2")
        #expect(await session.account.person?.name == "Ada King")
    }

    func bare(as subject: String, userinfo: Bool) -> Account {
        let held = Account.example(expiresIn: 30)
        let issuer = Issuer(issuer: held.issuer.issuer, authorizationEndpoint: held.issuer.authorizationEndpoint,
                            tokenEndpoint: held.issuer.tokenEndpoint,
                            userinfoEndpoint: userinfo ? held.issuer.issuer.appending(path: "userinfo") : nil,
                            jwksUri: held.issuer.jwksUri)
        return Account(issuer: issuer, client: held.client, scopes: held.scopes, resource: held.resource, tokens: held.tokens,
                       person: Person(subject: subject))
    }

    @Test func aBarePersonIsFilledInFromUserinfo() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada"])])
        }
        fake.on("GET", "/userinfo") { request in
            guard request.value(forHTTPHeaderField: "Authorization") == "Bearer access-2" else { return (401, [:]) }
            return (200, ["sub": "ada", "preferred_username": "ada", "email": "ada@example.com"])
        }
        let vault = MemoryVault()
        let session = Session(account: bare(as: "ada", userinfo: true), transport: fake, vault: vault)

        #expect(try await session.accessToken() == "access-2")
        #expect(await session.account.person?.nickname == "ada")
        #expect(await session.account.person?.email == "ada@example.com")
        #expect(await session.account.person?.shown == "ada")
        #expect(try Account.stored(in: vault)?.person?.nickname == "ada")
    }

    @Test func aStoredBarePersonIsIntroducedOnRequest() async throws {
        let fake = Fake()
        fake.on("GET", "/userinfo") { _ in (200, ["sub": "ada", "name": "Ada King", "preferred_username": "ada"]) }
        let vault = MemoryVault()
        let held = bare(as: "ada", userinfo: true)
        let session = Session(account: Account(issuer: held.issuer, client: held.client, scopes: held.scopes, resource: held.resource,
                                               tokens: Tokens(accessToken: "access-1", refreshToken: "refresh-1", expiresAt: Date(timeIntervalSinceNow: 3600)),
                                               person: held.person), transport: fake, vault: vault)

        #expect(await session.introduce()?.shown == "Ada King")
        #expect(await session.introduce()?.nickname == "ada")
        #expect(fake.requests(to: "/userinfo").count == 1)
        #expect(try Account.stored(in: vault)?.person?.name == "Ada King")
    }

    @Test func userinfoAboutAnotherSubjectIsIgnored() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada"])])
        }
        fake.on("GET", "/userinfo") { _ in (200, ["sub": "mallory", "preferred_username": "mallory"]) }
        let session = Session(account: bare(as: "ada", userinfo: true), transport: fake, vault: MemoryVault())

        #expect(try await session.accessToken() == "access-2")
        #expect(await session.account.person?.nickname == nil)
        #expect(await session.account.person?.shown == "ada")
    }

    @Test func aBareRefreshedIdTokenKeepsWhatIsKnownAboutThePerson() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada"])])
        }
        let session = Session(account: signedIn(as: "ada"), transport: fake, vault: MemoryVault())

        #expect(try await session.accessToken() == "access-2")
        #expect(await session.account.person?.name == "Ada Lovelace")
        #expect(fake.requests(to: "/userinfo").isEmpty)
    }

    @Test func aRefreshedIdTokenGivesThePersonTheirPicture() async throws {
        let fake = Fake()
        let photo = "https://masks.example/avatars/ada/photo/abc"
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900,
                   "id_token": Fake.idToken(["sub": "ada", "masks:avatars": ["photo": photo, "identicon": "https://masks.example/avatars/ada/identicon/def"]])])
        }
        let session = Session(account: signedIn(as: "ada"), transport: fake, vault: MemoryVault())

        #expect(try await session.accessToken() == "access-2")
        #expect(await session.account.person?.picture == URL(string: photo))
        #expect(await session.account.person?.name == "Ada Lovelace")
    }

    @Test func aPictureThatIsNotAWebAddressIsLeftOut() {
        let person = Person(claims: ["sub": "ada", "picture": "javascript:alert(1)", "masks:avatars": ["identicon": "file:///etc/passwd"]])

        #expect(person?.picture == nil)
    }

    @Test func aRefreshedIdTokenForAnotherPersonIsRefused() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "mallory"])])
        }
        let vault = MemoryVault()
        let session = Session(account: signedIn(as: "ada"), transport: fake, vault: vault)

        await #expect(throws: MasksError.signedOut) {
            try await session.accessToken()
        }
        #expect(try vault.read() == nil)
        await #expect(throws: MasksError.signedOut) {
            try await session.accessToken()
        }
        #expect(fake.requests(to: "/token").count == 1)
    }

    @Test func aRefreshedIdTokenSignedByAnotherKeyIsRefused() async throws {
        let fake = Fake()
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada"], key: "unpublished")])
        }
        let session = Session(account: signedIn(as: "ada"), transport: fake, vault: MemoryVault())

        await #expect(throws: MasksError.signedOut) {
            try await session.accessToken()
        }
    }

    @Test func aRefreshKeepsTheRotatedTokensWhenTheKeysCannotBeFetched() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        fake.on("GET", "/.well-known/jwks.json") { _ in (503, Data()) }
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "refresh_token": "refresh-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada", "name": "Ada King"])])
        }
        let session = Session(account: signedIn(as: "ada"), transport: fake, vault: vault)

        #expect(try await session.accessToken() == "access-2")
        #expect(await session.account.person?.name == "Ada Lovelace")
        #expect(try Account.stored(in: vault)?.tokens.refreshToken == "refresh-2")
    }

    @Test func aRefreshKeepsTheRotatedTokensForAnAccountStoredWithoutAKeysAddress() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        var account = signedIn(as: "ada")
        account.issuer = Issuer(issuer: account.issuer.issuer, authorizationEndpoint: account.issuer.authorizationEndpoint,
                                tokenEndpoint: account.issuer.tokenEndpoint, revocationEndpoint: account.issuer.revocationEndpoint)
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-2", "refresh_token": "refresh-2", "expires_in": 900, "id_token": Fake.idToken(["sub": "ada"])])
        }
        let session = Session(account: account, transport: fake, vault: vault)

        #expect(try await session.accessToken() == "access-2")
        #expect(try Account.stored(in: vault)?.tokens.refreshToken == "refresh-2")
    }
}
