import Foundation
import Testing
@testable import Masks

@Suite struct UpgradeTests {
    let redirect = URL(string: "app://oauth/callback")!

    @discardableResult
    func signedIn(_ fake: Fake, vault: Vault = MemoryVault()) -> Session {
        var account = Account.example()
        account.person = Person(subject: "ada", nickname: "ada")
        fake.on("PUT", "/register/client-1") { _ in (200, ["client_id": "client-1"]) }
        fake.on("POST", "/session_transfer") { _ in (200, ["session_transfer_token": "transfer-1", "expires_in": 60]) }
        fake.on("POST", "/revoke") { _ in (200, [:] as [String: Any]) }
        return Session(account: account, transport: fake, vault: vault)
    }

    func callback(_ upgrade: Upgrade) -> URL {
        URL(string: "app://oauth/callback?code=code-1&state=\(upgrade.pending.state)&iss=https://masks.example.com")!
    }

    func answering(_ fake: Fake, as subject: String, nonce: String, scope: String) {
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-9", "refresh_token": "refresh-9", "expires_in": 900, "scope": scope,
                   "id_token": Fake.idToken(["sub": subject, "nonce": nonce])])
        }
    }

    @Test func anUpgradeKeepsTheClientAndCarriesTheSession() async throws {
        let fake = Fake()
        let session = signedIn(fake)

        let upgrade = try await session.beginUpgrade(to: ["app:admin"], redirectURI: redirect)

        let widened = fake.requests(to: "/register/client-1")[0]
        #expect(widened.httpMethod == "PUT")
        #expect(widened.value(forHTTPHeaderField: "Authorization") == "Bearer reg-1")
        #expect(Fake.json(widened)["scope"] as? String == "openid offline_access app:read app:admin")

        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: upgrade.url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
        #expect(items["client_id"] == "client-1")
        #expect(items["scope"] == "openid offline_access app:read app:admin")
        #expect(items["session_transfer_token"] == "transfer-1")
        #expect(items["login_hint"] == "ada")
        #expect(upgrade.carriesSession)
        #expect(fake.requests(to: "/register").isEmpty)
    }

    @Test func scopesTheClientAlreadyHasLeaveItsRegistrationAlone() async throws {
        let fake = Fake()

        _ = try await signedIn(fake).beginUpgrade(to: ["app:read"], redirectURI: redirect)

        #expect(fake.requests(to: "/register/client-1").isEmpty)
    }

    @Test func anUpgradeWithoutATransferStillOpensThePage() async throws {
        let fake = Fake()
        let session = signedIn(fake)
        fake.on("POST", "/session_transfer") { _ in (400, ["error": "invalid_request"]) }

        let upgrade = try await session.beginUpgrade(to: ["app:admin"], redirectURI: redirect)

        #expect(!upgrade.carriesSession)
        #expect(!upgrade.url.absoluteString.contains("session_transfer_token"))
    }

    @Test func finishingSwapsTheTokensAndRevokesTheOldOnes() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        let session = signedIn(fake, vault: vault)
        let upgrade = try await session.beginUpgrade(to: ["app:admin"], redirectURI: redirect)
        answering(fake, as: "ada", nonce: upgrade.pending.nonce, scope: "openid offline_access app:read app:admin")

        try await session.finishUpgrade(upgrade, callback: callback(upgrade))

        #expect(await session.holds(["app:admin"]))
        #expect(try await session.accessToken() == "access-9")
        #expect(try Account.stored(in: vault)?.tokens.refreshToken == "refresh-9")
        #expect(Fake.form(fake.requests(to: "/revoke")[0])["token"] == "refresh-1")
    }

    @Test func anotherPersonChangesNothing() async throws {
        let fake = Fake()
        let session = signedIn(fake)
        let upgrade = try await session.beginUpgrade(to: ["app:admin"], redirectURI: redirect)
        answering(fake, as: "grace", nonce: upgrade.pending.nonce, scope: "openid offline_access app:read app:admin")

        await #expect(throws: MasksError.otherPerson) {
            try await session.finishUpgrade(upgrade, callback: callback(upgrade))
        }

        #expect(try await session.accessToken() == "access-1")
        #expect(fake.requests(to: "/revoke").map { Fake.form($0)["token"] } == ["refresh-9"])
    }

    @Test func aDeclinedUpgradeKeepsTheClientAndTheTokens() async throws {
        let fake = Fake()
        let session = signedIn(fake)
        let upgrade = try await session.beginUpgrade(to: ["app:admin"], redirectURI: redirect)

        await #expect(throws: MasksError.signInRefused("no")) {
            try await session.finishUpgrade(upgrade, callback: URL(string: "app://oauth/callback?error=access_denied&error_description=no")!)
        }

        #expect(try await session.accessToken() == "access-1")
        #expect(!fake.seen.contains { $0.httpMethod == "DELETE" })
    }

    @Test func aRefreshUnderWayDoesNotUndoAnUpgrade() async throws {
        let fake = Fake()
        signedIn(fake)
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "refresh_token": "refresh-2", "expires_in": 900]) }
        let session = Session(account: .example(expiresIn: 0), transport: fake, vault: MemoryVault())
        var gained = Account.example()
        gained.tokens = Tokens(accessToken: "access-9", refreshToken: "refresh-9", expiresAt: .distantFuture)

        async let refreshed = session.accessToken()
        async let adopted = session.adopt(gained)
        _ = try await (refreshed, adopted)

        #expect(try await session.accessToken() == "access-9")
    }
}
