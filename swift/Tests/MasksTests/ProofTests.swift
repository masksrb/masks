import CryptoKit
import Foundation
import Testing
@testable import Masks

final class FullVault: Vault, @unchecked Sendable {
    let held = MemoryVault()
    var full = false

    func read() throws -> Data? { try held.read() }
    func write(_ data: Data) throws {
        if full { throw MasksError.keychain(-34) }
        try held.write(data)
    }
    func erase() throws { try held.erase() }
}

@Suite struct ProofTests {
    let api = URL(string: "https://app.example.com/api/items?page=2#top")!
    let redirect = URL(string: "app://oauth/callback")!

    func account(key: DeviceKey?, expiresIn: TimeInterval = 3600, issuer: Issuer = .example) -> Account {
        var account = Account.example(expiresIn: expiresIn)
        account.issuer = issuer
        account.key = key
        account.tokens.tokenType = key == nil ? "Bearer" : "DPoP"
        return account
    }

    func read(_ request: URLRequest) throws -> (header: [String: Any], claims: [String: Any]) {
        let proof = try #require(request.value(forHTTPHeaderField: "DPoP"))
        let parts = proof.split(separator: ".").map(String.init)
        let object = { (part: String) in try JSONSerialization.jsonObject(with: Data(base64url: part)!) as! [String: Any] }
        let header = try object(parts[0])
        let jwk = header["jwk"] as! [String: String]
        let key = try P256.Signing.PublicKey(rawRepresentation: Data(base64url: jwk["x"]!)! + Data(base64url: jwk["y"]!)!)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: Data(base64url: parts[2])!)

        #expect(key.isValidSignature(signature, for: Data("\(parts[0]).\(parts[1])".utf8)))
        return (header, try object(parts[1]))
    }

    func supporting(_ fake: Fake) {
        let metadata = fake.metadata.merging(["dpop_signing_alg_values_supported": ["ES256"]]) { _, given in given }
        fake.on("GET", "/.well-known/openid-configuration") { _ in (200, metadata) }
    }

    @Test func theThumbprintIsTheOneRFC7638Names() throws {
        let raw = Data(base64url: "f83OJ3D2xF1Bg8vub9tLe1gHMzV76e8Tus9uPHvRVEU")! + Data(base64url: "x_FEzRu9m36HLN_tue659LNpXW6pCyStikYjKIWI5a0")!
        let jwk = try P256.Signing.PublicKey(rawRepresentation: raw).jwk

        #expect(jwk["x"] == "f83OJ3D2xF1Bg8vub9tLe1gHMzV76e8Tus9uPHvRVEU")
        #expect(jwk["y"] == "x_FEzRu9m36HLN_tue659LNpXW6pCyStikYjKIWI5a0")

        let key = DeviceKey.software()
        let held = try key.jwk
        let canonical = "{\"crv\":\"P-256\",\"kty\":\"EC\",\"x\":\"\(held["x"]!)\",\"y\":\"\(held["y"]!)\"}"
        #expect(try key.thumbprint == Data(SHA256.hash(data: Data(canonical.utf8))).base64url)
    }

    @Test func aRequestCarriesAProofForItsMethodItsAddressAndItsToken() async throws {
        let fake = Fake()
        let key = DeviceKey.software()
        fake.on("DELETE", "/api/items", host: "app.example.com") { _ in (200, [:] as [String: Any]) }
        let session = Session(account: account(key: key), transport: fake, vault: MemoryVault())
        var request = URLRequest(url: api)
        request.httpMethod = "DELETE"

        _ = try await session.send(request)
        _ = try await session.send(request)

        let sent = fake.requests(to: "/api/items")
        let (header, claims) = try read(sent[0])
        #expect(sent[0].value(forHTTPHeaderField: "Authorization") == "DPoP access-1")
        #expect(header["typ"] as? String == "dpop+jwt")
        #expect(claims["htm"] as? String == "DELETE")
        #expect(claims["htu"] as? String == "https://app.example.com/api/items")
        #expect(claims["ath"] as? String == Data(SHA256.hash(data: Data("access-1".utf8))).base64url)
        #expect(claims["jti"] as? String != (try read(sent[1])).claims["jti"] as? String)
    }

    @Test func aSignedRequestCarriesTheSameHeaders() async throws {
        let bound = Session(account: account(key: .software()), transport: Fake(), vault: MemoryVault())
        let bare = Session(account: account(key: nil), transport: Fake(), vault: MemoryVault())

        let signed = try await bound.signed(URLRequest(url: api))
        #expect(signed.value(forHTTPHeaderField: "Authorization") == "DPoP access-1")
        #expect(try read(signed).claims["htm"] as? String == "GET")
        #expect(try await bare.signed(URLRequest(url: api)).value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
    }

    @Test func everyCallThatSpendsTheRefreshTokenProvesTheKey() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "refresh_token": "refresh-2", "token_type": "DPoP", "expires_in": 900]) }
        fake.on("POST", "/session_transfer") { _ in (200, ["session_transfer_token": "transfer-1"]) }
        let key = DeviceKey.software()
        let session = Session(account: account(key: key, expiresIn: 0), transport: fake, vault: vault)

        _ = try await session.accessToken()
        _ = try await session.transferSession()

        #expect(try read(fake.requests(to: "/token")[0]).claims["htu"] as? String == "https://masks.example.com/token")
        #expect(try read(fake.requests(to: "/token")[0]).claims["ath"] == nil)
        #expect(try read(fake.requests(to: "/session_transfer")[0]).claims["htm"] as? String == "POST")
        #expect(try Account.stored(in: vault)?.key == key)
    }

    @Test func aWrongClockIsSetFromTheAnswerAndTheRequestIsSentAgain() async throws {
        let transport = Skewed(by: 3600)
        let session = Session(account: account(key: .software()), transport: transport, vault: MemoryVault())

        let (_, response) = try await session.send(URLRequest(url: api))
        _ = try await session.send(URLRequest(url: api))

        #expect(response.statusCode == 200)
        #expect(transport.seen.count == 3)
    }

    @Test func aNonceTheServerAsksForIsSentFromThenOn() async throws {
        let transport = Nonced()
        let session = Session(account: account(key: .software()), transport: transport, vault: MemoryVault())

        _ = try await session.send(URLRequest(url: api))
        let (_, response) = try await session.send(URLRequest(url: api))

        #expect(response.statusCode == 200)
        #expect(transport.seen.count == 3)
    }

    @Test func aRefusedProofNeverSignsThePersonOut() async throws {
        let fake = Fake()
        let vault = MemoryVault(Data("something".utf8))
        let refusal = ["error": "invalid_dpop_proof", "error_description": "that proof was made in the future"]
        fake.on("POST", "/token") { _ in (400, refusal) }
        fake.on("GET", "/api/items", host: "app.example.com") { _ in (401, refusal) }
        let expired = Session(account: account(key: .software(), expiresIn: 0), transport: fake, vault: vault)
        let fresh = Session(account: account(key: .software()), transport: fake, vault: vault)

        await #expect(throws: MasksError.proofRefused("that proof was made in the future (invalid_dpop_proof)")) { try await expired.accessToken() }
        await #expect(throws: MasksError.proofRefused("that proof was made in the future (invalid_dpop_proof)")) { try await fresh.send(URLRequest(url: api)) }
        #expect(try vault.read() != nil)
        #expect(fake.requests(to: "/token").count == 2)
    }

    @Test func aSignInThatWasABearerMovesToAKeyWithoutSigningInAgain() async throws {
        let fake = Fake()
        supporting(fake)
        let vault = MemoryVault()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-2", "refresh_token": "refresh-2", "token_type": "DPoP", "expires_in": 900]) }
        var held = account(key: nil)
        let session = Session(account: held, transport: fake, vault: vault)

        try await session.adoptDPoP()
        #expect(try await session.accessToken() == held.tokens.accessToken)
        #expect(fake.requests(to: "/token").isEmpty)

        held.tokens.expiresAt = .now
        let due = Session(account: held, transport: fake, vault: vault)
        try await due.adoptDPoP()
        #expect(try await due.accessToken() == "access-2")
        try await due.adoptDPoP()

        let stored = try #require(try Account.stored(in: vault))
        #expect(await due.isDPoP)
        #expect(stored.key != nil)
        #expect(stored.tokens.refreshToken == "refresh-2")
        #expect(fake.requests(to: "/token").count == 1)
        #expect(try read(fake.requests(to: "/token")[0]).header["jwk"] as? [String: String] == stored.key!.jwk)
    }

    @Test func credentialsNeverFollowARedirectToAnotherServer() {
        let page = URL(string: "https://masks.example.com/token")!
        let same = URLRequest(url: URL(string: "https://masks.example.com/other")!)
        let elsewhere = URLRequest(url: URL(string: "https://elsewhere.example.com/token")!)
        var signed = URLRequest(url: page)
        signed.setValue("Bearer access-1", forHTTPHeaderField: "Authorization")

        #expect(CarefulRedirects.follows(signed, to: same))
        #expect(!CarefulRedirects.follows(signed, to: elsewhere))
        #expect(!CarefulRedirects.follows(.form(page, fields: []), to: elsewhere))
        #expect(CarefulRedirects.follows(URLRequest(url: page), to: elsewhere))
    }

    @Test func anIssuerWithoutDPoPLeavesTheSignInAsItWas() async throws {
        let fake = Fake()
        let session = Session(account: account(key: nil), transport: fake, vault: MemoryVault())

        try await session.adoptDPoP()

        #expect(await !session.isDPoP)
        #expect(fake.requests(to: "/token").isEmpty)
    }

    @Test func aSignInBindsItsCodeAndItsTokensToTheKey() async throws {
        let fake = Fake()
        supporting(fake)
        let vault = MemoryVault()
        fake.on("POST", "/register") { _ in (201, ["client_id": "client-1"]) }
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-1", "refresh_token": "refresh-1", "token_type": "DPoP", "expires_in": 900]) }
        let authorization = Authorization(transport: fake, vault: vault)

        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "App", redirectURI: redirect, scopes: ["app:read"], dpop: true)
        let query = URLComponents(url: pending.url, resolvingAgainstBaseURL: false)!.queryItems!
        let callback = URL(string: "app://oauth/callback?code=c&state=\(pending.state)&iss=https://masks.example.com")!
        let account = try await authorization.finish(pending, callback: callback)

        #expect(Fake.json(fake.requests(to: "/register")[0])["dpop_bound_access_tokens"] as? Bool == true)
        #expect(query.first { $0.name == "dpop_jkt" }?.value == (try account.key?.thumbprint))
        #expect(try read(fake.requests(to: "/token")[0]).header["jwk"] as? [String: String] == account.key!.jwk)
        #expect(try Account.stored(in: vault)?.tokens.isDPoP == true)
    }

    @Test func aSignInIsRefusedWhenItsTokensAreNotHeldToTheKeyItAskedFor() async throws {
        let fake = Fake()
        supporting(fake)
        fake.on("POST", "/register") { _ in (201, ["client_id": "client-1"]) }
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-1", "token_type": "Bearer", "expires_in": 900]) }
        let vault = MemoryVault()
        let authorization = Authorization(transport: fake, vault: vault)
        let pending = try await authorization.connect(issuer: fake.issuer, clientName: "App", redirectURI: redirect, scopes: ["app:read"], dpop: true)
        let callback = URL(string: "app://oauth/callback?code=c&state=\(pending.state)&iss=https://masks.example.com")!

        await #expect(throws: MasksError.tokenRefused("It did not tie the sign-in to this device.")) {
            try await authorization.finish(pending, callback: callback)
        }
        #expect(try vault.read() == nil)
    }

    @Test func aRefreshUsesTheTokenAnotherProcessRotatedTo() async throws {
        let fake = Fake()
        let vault = MemoryVault()
        fake.on("POST", "/token") { _ in (200, ["access_token": "access-3", "refresh_token": "refresh-3", "token_type": "DPoP", "expires_in": 900]) }
        let key = DeviceKey.software()
        var rotated = account(key: key, expiresIn: 0)
        rotated.tokens.accessToken = "access-2"
        rotated.tokens.refreshToken = "refresh-2"
        try rotated.store(in: vault)
        let session = Session(account: account(key: nil, expiresIn: 0), transport: fake, vault: vault)

        _ = try await session.accessToken()

        let sent = fake.requests(to: "/token")[0]
        #expect(Fake.form(sent)["refresh_token"] == "refresh-2")
        #expect(try read(sent).header["jwk"] as? [String: String] == key.jwk)
    }

    @Test func aTokenAlreadySpentIsNeverTakenBackFromTheVault() async throws {
        let fake = Fake()
        let vault = FullVault()
        try account(key: nil, expiresIn: 0).store(in: vault)
        fake.on("POST", "/token") { request in
            let next = Fake.form(request)["refresh_token"] == "refresh-1" ? "2" : "3"
            return (200, ["access_token": "access-\(next)", "refresh_token": "refresh-\(next)", "expires_in": 1])
        }
        let session = Session(account: account(key: nil, expiresIn: 0), transport: fake, vault: vault)

        vault.full = true
        await #expect(throws: MasksError.keychain(-34)) { try await session.accessToken() }
        vault.full = false
        #expect(try await session.accessToken() == "access-3")

        #expect(fake.requests(to: "/token").map { Fake.form($0)["refresh_token"] } == ["refresh-1", "refresh-2"])
    }

    @Test func aKeyMadeOnThisDeviceSignsAfterItIsStoredAndReadBack() throws {
        let key = try DeviceKey.make()
        let read = try JSON.decoder.decode(DeviceKey.self, from: JSON.encoder.encode(key))
        let message = Data("held".utf8)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: read.sign(message))

        #expect(try key.publicKey.isValidSignature(signature, for: message))
    }

    @Test func aKeyThatCannotBeReadSaysSo() {
        let broken = DeviceKey(kind: .software, data: Data("broken".utf8))

        #expect(throws: MasksError.deviceKeyUnavailable) { try broken.sign(Data()) }
    }
}

final class Skewed: Transport, @unchecked Sendable {
    let offset: TimeInterval
    private(set) var seen: [URLRequest] = []

    init(by offset: TimeInterval) { self.offset = offset }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        seen.append(request)
        let parts = request.value(forHTTPHeaderField: "DPoP")!.split(separator: ".").map(String.init)
        let claims = try JSONSerialization.jsonObject(with: Data(base64url: parts[1])!) as! [String: Any]
        let now = Date.now.addingTimeInterval(offset)
        let made = claims["iat"] as! Double
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        let good = abs(made - now.timeIntervalSince1970) < 60
        let headers = ["Date": formatter.string(from: now)].merging(good ? [:] : ["WWW-Authenticate": "DPoP error=\"invalid_dpop_proof\""]) { $1 }
        return (Data(), HTTPURLResponse(url: request.url!, statusCode: good ? 200 : 401, httpVersion: nil, headerFields: headers)!)
    }
}

final class Nonced: Transport, @unchecked Sendable {
    private(set) var seen: [URLRequest] = []

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        seen.append(request)
        let parts = request.value(forHTTPHeaderField: "DPoP")!.split(separator: ".").map(String.init)
        let claims = try JSONSerialization.jsonObject(with: Data(base64url: parts[1])!) as! [String: Any]
        let good = claims["nonce"] as? String == "nonce-1"
        let headers = ["DPoP-Nonce": "nonce-1", "WWW-Authenticate": good ? "" : "DPoP error=\"use_dpop_nonce\""]
        return (Data(), HTTPURLResponse(url: request.url!, statusCode: good ? 200 : 401, httpVersion: nil, headerFields: headers)!)
    }
}
