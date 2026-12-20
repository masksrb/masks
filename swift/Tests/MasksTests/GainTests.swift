import Foundation
import Testing
@testable import Masks

final class Opened: @unchecked Sendable {
    var upgrades: [Upgrade] = []
}

@Suite struct GainTests {
    let admin = "app:admin"
    let redirect = URL(string: "app://oauth/callback")!

    func session(_ fake: Fake, approves: Bool = false) -> Session {
        fake.on("PUT", "/register/client-1") { request in (200, ["client_id": "client-1", "scope": Fake.json(request)["scope"]!]) }
        fake.on("POST", "/session_transfer") { _ in (200, ["session_transfer_token": "transfer-1"]) }
        fake.on("POST", "/revoke") { _ in (200, [:] as [String: Any]) }
        fake.on("POST", "/approval_keys") { _ in (201, ["key_id": "k"]) }

        let known = Issuer.example
        var account = Account.example()
        account.issuer = Issuer(issuer: known.issuer, authorizationEndpoint: known.authorizationEndpoint, tokenEndpoint: known.tokenEndpoint,
                                revocationEndpoint: known.revocationEndpoint, jwksUri: known.jwksUri,
                                approvalKeyEndpoint: approves ? URL(string: "https://masks.example.com/approval_keys") : nil)
        account.tokens.scope = approves ? "openid masks:approve" : "openid"
        account.person = Person(subject: "ada")
        return Session(account: account, transport: fake, vault: MemoryVault(), approver: SoftwareApprover())
    }

    func answering(_ fake: Fake, _ opened: Opened, granting scope: String) -> @Sendable (Upgrade) async throws -> URL {
        { upgrade in
            opened.upgrades.append(upgrade)
            fake.on("POST", "/token") { _ in
                (200, ["access_token": "access-9", "refresh_token": "refresh-9", "expires_in": 900, "scope": scope,
                       "id_token": Fake.idToken(["sub": "ada", "nonce": upgrade.pending.nonce])])
            }
            return URL(string: "app://oauth/callback?code=code-1&state=\(upgrade.pending.state)&iss=https://masks.example.com")!
        }
    }

    @Test func aPermissionIsAddedWithoutSigningOut() async throws {
        let (fake, opened) = (Fake(), Opened())
        let session = session(fake)

        try await session.gain([admin], reason: "Continue", redirectURI: redirect, approvals: false,
                               present: answering(fake, opened, granting: "openid \(admin)"))

        #expect(opened.upgrades.count == 1)
        #expect(opened.upgrades[0].carriesSession)
        #expect(await session.holds([admin]))
        #expect(!fake.seen.contains { $0.httpMethod == "DELETE" })
        #expect(fake.requests(to: "/register").isEmpty)
    }

    @Test func anAccountWithoutThePermissionSaysSoAndStaysSignedIn() async throws {
        let fake = Fake()
        let session = session(fake)

        await #expect(throws: MasksError.scopesRefused([admin])) {
            try await session.gain([admin], reason: "Continue", redirectURI: redirect, approvals: false,
                                   present: answering(fake, Opened(), granting: "openid"))
        }
        #expect(try await session.accessToken() == "access-9")
    }

    @Test func aKeyAddsThePermissionWithoutAPage() async throws {
        let (fake, opened) = (Fake(), Opened())
        let session = session(fake, approves: true)
        try await session.enrollApproval(reason: "Approve")
        fake.on("POST", "/token") { [admin] _ in
            (200, ["access_token": "access-9", "refresh_token": "refresh-9", "expires_in": 900, "scope": "openid masks:approve \(admin)"])
        }

        try await session.gain([admin], reason: "Continue", redirectURI: redirect, approvals: true, present: answering(fake, opened, granting: ""))

        #expect(opened.upgrades.isEmpty)
        #expect(await session.holds([admin]))
    }

    @Test func aKeyMasksNoLongerKnowsOpensThePageInstead() async throws {
        let (fake, opened) = (Fake(), Opened())
        let session = session(fake, approves: true)
        try await session.enrollApproval(reason: "Approve")
        fake.on("POST", "/token") { _ in (400, ["error": "invalid_grant", "error_description": "no key"]) }

        try await session.gain([admin], reason: "Continue", redirectURI: redirect, approvals: false,
                               present: answering(fake, opened, granting: "openid \(admin)"))

        #expect(opened.upgrades.count == 1)
        #expect(await session.holds([admin]))
    }
}
