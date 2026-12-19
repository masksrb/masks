import CryptoKit
import Foundation
import Testing
@testable import Masks

final class SoftwareApprover: Approver, @unchecked Sendable {
    private(set) var key: P256.Signing.PrivateKey?
    var refuses = false
    var whileAsking: (@Sendable () async -> Void)?

    var publicKey: Data? { key?.publicKey.x963Representation }

    func make() throws -> Data {
        let made = P256.Signing.PrivateKey()
        key = made
        return made.publicKey.x963Representation
    }

    func sign(_ message: Data, reason: String) async throws -> Data {
        if refuses { throw MasksError.approvalCancelled }
        await whileAsking?()
        return try key!.signature(for: message).rawRepresentation
    }

    func forget() { key = nil }
}

final class Slow: Transport, @unchecked Sendable {
    let inner = Fake()

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        if request.url?.path == "/token", Fake.form(request)["grant_type"] == "refresh_token" { try await Task.sleep(for: .milliseconds(200)) }
        return try await inner.send(request)
    }
}

@Suite struct ApprovalTests {
    let redirect = URL(string: "app://oauth/callback")!

    func session(_ fake: Fake, _ approver: SoftwareApprover, scope: String = "openid app:read masks:approve") -> Session {
        fake.on("PUT", "/register/client-1") { request in (200, ["client_id": "client-1", "scope": Fake.json(request)["scope"]!]) }
        fake.on("POST", "/approval_keys") { _ in (201, ["key_id": "k", "expires_in": 60]) }
        fake.on("POST", "/revoke") { _ in (200, [:] as [String: Any]) }

        let known = Account.example()
        let issuer = Issuer(issuer: known.issuer.issuer, authorizationEndpoint: known.issuer.authorizationEndpoint,
                            tokenEndpoint: known.issuer.tokenEndpoint, revocationEndpoint: known.issuer.revocationEndpoint,
                            approvalKeyEndpoint: URL(string: "https://masks.example.com/approval_keys")!)
        let account = Account(issuer: issuer, client: known.client, scopes: ["openid", "app:read", "masks:approve"], resource: nil,
                              tokens: Tokens(accessToken: "access-1", refreshToken: "refresh-1", scope: scope, expiresAt: .distantFuture),
                              person: Person(subject: "ada"))
        return Session(account: account, transport: fake, vault: MemoryVault(), approver: approver)
    }

    func read(_ jwt: String) throws -> (header: [String: Any], claims: [String: Any], signed: Data, signature: Data) {
        let parts = jwt.split(separator: ".").map(String.init)
        let object = { (part: String) in try JSONSerialization.jsonObject(with: Data(base64url: part)!) as! [String: Any] }
        return (try object(parts[0]), try object(parts[1]), Data("\(parts[0]).\(parts[1])".utf8), Data(base64url: parts[2])!)
    }

    @Test func enrollingSendsThePublicKeyAndProvesIt() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let session = session(fake, approver)

        try await session.enrollApproval(reason: "Approve")

        let sent = Fake.form(fake.requests(to: "/approval_keys")[0])
        let (header, claims, signed, signature) = try read(sent["assertion"]!)
        let jwk = header["jwk"] as! [String: String]
        #expect(header["typ"] as? String == "masks-approval+jwt")
        #expect(Set(jwk.keys) == ["kty", "crv", "x", "y"])
        #expect(Data([4]) + Data(base64url: jwk["x"]!)! + Data(base64url: jwk["y"]!)! == approver.publicKey)
        #expect(claims["scope"] as? String == "masks:approve")
        #expect(claims["aud"] as? String == "https://masks.example.com")
        #expect(claims["rth"] as? String == Data(SHA256.hash(data: Data("refresh-1".utf8))).base64url)
        #expect(approver.key!.publicKey.isValidSignature(try .init(rawRepresentation: signature), for: signed))
        #expect(await session.canApprove)
    }

    @Test func anOldSignInAsksForNoGlance() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let held = await session(fake, approver).account
        var account = held
        account.tokens = Tokens(accessToken: "access-1", refreshToken: "refresh-1",
                                idToken: Fake.idToken(["auth_time": Date.now.timeIntervalSince1970 - 3600]), scope: "masks:approve", expiresAt: .distantFuture)
        let session = Session(account: account, transport: fake, vault: MemoryVault(), approver: approver)

        await #expect(throws: MasksError.approvalUnavailable) { try await session.enrollApproval(reason: "Approve") }
        #expect(approver.key == nil)
        #expect(fake.requests(to: "/approval_keys").isEmpty)
    }

    @Test func aRefusedKeyIsForgotten() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let session = session(fake, approver)
        fake.on("POST", "/approval_keys") { _ in (400, ["error": "invalid_request", "error_description": "too late"]) }

        await #expect(throws: MasksError.self) { try await session.enrollApproval(reason: "Approve") }
        #expect(await !session.canApprove)
    }

    @Test func approvingAddsTheScopeWithoutAPage() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let session = session(fake, approver)
        try await session.enrollApproval(reason: "Approve")
        fake.on("POST", "/token") { _ in
            (200, ["access_token": "access-9", "refresh_token": "refresh-9", "expires_in": 900, "scope": "openid app:read app:admin masks:approve"])
        }

        try await session.approve(["app:admin"], reason: "Approve")

        let sent = Fake.form(fake.requests(to: "/token")[0])
        #expect(sent["grant_type"] == "urn:masks:params:oauth:grant-type:approval")
        #expect(sent["scope"] == "app:admin")
        #expect(try read(sent["assertion"]!).claims["scope"] as? String == "app:admin")
        #expect(Fake.json(fake.requests(to: "/register/client-1")[0])["scope"] as? String == "openid app:read masks:approve app:admin")
        #expect(await session.holds(["app:admin"]))
        #expect(await session.canApprove)
        #expect(try await session.accessToken() == "access-9")
    }

    @Test func cancellingOrARefusalKeepsTheSignIn() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let session = session(fake, approver)
        try await session.enrollApproval(reason: "Approve")

        approver.refuses = true
        await #expect(throws: MasksError.approvalCancelled) { try await session.approve(["app:admin"], reason: "Approve") }
        #expect(fake.requests(to: "/token").isEmpty)

        approver.refuses = false
        fake.on("POST", "/token") { _ in (400, ["error": "invalid_scope", "error_description": "no"]) }
        await #expect(throws: MasksError.scopesRefused(["app:admin"])) { try await session.approve(["app:admin"], reason: "Approve") }
        #expect(try await session.accessToken() == "access-1")
    }

    @Test func aRefreshDuringTheGlanceIsSignedForAgain() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let session = session(fake, approver)
        try await session.enrollApproval(reason: "Approve")
        fake.on("POST", "/token") { request in
            let sent = Fake.form(request)
            let gained = sent["grant_type"] != "refresh_token"
            return (200, ["access_token": gained ? "access-9" : "access-2", "refresh_token": gained ? "refresh-9" : "refresh-2", "expires_in": 900,
                          "scope": gained ? "openid app:read app:admin masks:approve" : "openid app:read masks:approve"])
        }
        fake.on("GET", "/thing") { request in
            (request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1" ? 401 : 200, [:] as [String: Any])
        }
        approver.whileAsking = {
            _ = try? await session.send(URLRequest(url: URL(string: "https://masks.example.com/thing")!))
        }

        try await session.approve(["app:admin"], reason: "Approve")

        let last = Fake.form(fake.requests(to: "/token").last!)
        #expect(last["refresh_token"] == "refresh-2")
        #expect(try read(last["assertion"]!).claims["rth"] as? String == Data(SHA256.hash(data: Data("refresh-2".utf8))).base64url)
        #expect(await session.holds(["app:admin"]))
    }

    @Test(.timeLimit(.minutes(1))) func aRefreshThatOutlastsTheGlanceIsWaitedFor() async throws {
        let fake = Slow()
        let approver = SoftwareApprover()
        let session = session(fake.inner, approver)
        let slow = Session(account: await session.account, transport: fake, vault: MemoryVault(), approver: approver)
        _ = try approver.make()
        fake.inner.on("POST", "/token") { request in
            let gained = Fake.form(request)["grant_type"] != "refresh_token"
            return (200, ["access_token": gained ? "access-9" : "access-2", "refresh_token": gained ? "refresh-9" : "refresh-2", "expires_in": 900,
                          "scope": gained ? "openid app:read app:admin masks:approve" : "openid app:read masks:approve"])
        }
        fake.inner.on("GET", "/thing") { request in
            (request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1" ? 401 : 200, [:] as [String: Any])
        }
        approver.whileAsking = {
            Task { _ = try? await slow.send(URLRequest(url: URL(string: "https://masks.example.com/thing")!)) }
            try? await Task.sleep(for: .milliseconds(50))
        }

        try await slow.approve(["app:admin"], reason: "Approve")

        #expect(await slow.holds(["app:admin"]))
        #expect(Fake.form(fake.inner.requests(to: "/token").last!)["refresh_token"] == "refresh-2")
    }

    @Test func aTokenRotatedByAnExtensionIsTheOneSignedFor() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let account = await session(fake, approver).account
        let vault = MemoryVault()
        _ = try approver.make()
        let session = Session(account: account, transport: fake, vault: vault, approver: approver)
        var rotated = account
        rotated.tokens = Tokens(accessToken: "access-5", refreshToken: "refresh-5", scope: "openid masks:approve", expiresAt: .distantFuture)
        try rotated.store(in: vault)
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-9", "refresh_token": "refresh-9", "scope": "app:admin"]) }

        try await session.approve(["app:admin"], reason: "Approve")

        #expect(Fake.form(fake.requests(to: "/token")[0])["refresh_token"] == "refresh-5")
    }

    @Test func aKeyMasksDoesNotKnowIsForgotten() async throws {
        let fake = Fake()
        let approver = SoftwareApprover()
        let session = session(fake, approver)
        _ = try approver.make()
        fake.on("POST", "/token") { _ in (400, ["error": "invalid_grant", "error_description": "this sign-in holds no approval key"]) }

        await #expect(throws: MasksError.self) { try await session.approve(["app:admin"], reason: "Approve") }
        #expect(await !session.canApprove)
        #expect(try await session.accessToken() == "access-1")
    }

    @Test func signingOutForgetsTheKey() async throws {
        let approver = SoftwareApprover()
        let session = session(Fake(), approver)
        try await session.enrollApproval(reason: "Approve")

        await session.signOut()

        #expect(approver.key == nil)
    }

    @Test func connectingAsksForApprovalsOnlyWhereMasksOffersThem() async throws {
        let fake = Fake()
        fake.on("POST", "/register") { request in (201, ["client_id": "client-1", "scope": Fake.json(request)["scope"]!]) }
        let authorization = Authorization(transport: fake, vault: MemoryVault())

        let without = try await authorization.connect(issuer: fake.issuer, clientName: "App", redirectURI: redirect, scopes: ["openid"], approvals: true)
        #expect(without.scopes == ["openid"])

        var metadata = fake.metadata
        metadata["approval_key_endpoint"] = "https://masks.example.com/approval_keys"
        fake.on("GET", "/.well-known/openid-configuration") { _ in (200, metadata) }
        let with = try await authorization.connect(issuer: fake.issuer, clientName: "App", redirectURI: redirect, scopes: ["openid"], approvals: true)
        #expect(with.scopes == ["openid", "masks:approve"])
        #expect((Fake.json(fake.requests(to: "/register").last!)["grant_types"] as? [String])?.count == 3)

        fake.on("POST", "/register") { _ in (201, ["client_id": "client-1", "scope": "openid"]) }
        let limited = try await authorization.connect(issuer: fake.issuer, clientName: "App", redirectURI: redirect, scopes: ["openid"], approvals: true)
        #expect(limited.scopes == ["openid"])
    }
}
