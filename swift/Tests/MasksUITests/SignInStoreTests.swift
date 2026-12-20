import Foundation
import Testing
@testable import Masks
@testable import MasksUI

final class Answers: Transport, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var seen: [URLRequest] = []
    var token: (Int, [String: Any]) = (200, ["access_token": "access-1", "refresh_token": "refresh-1", "token_type": "DPoP",
                                             "scope": "app:read", "expires_in": 900])

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (status, body): (Int, [String: Any]) = lock.withLock {
            seen.append(request)
            let base = "https://masks.example.com"
            switch request.url!.path {
            case "/.well-known/openid-configuration":
                return (200, ["issuer": base, "authorization_endpoint": "\(base)/authorize", "token_endpoint": "\(base)/token",
                              "registration_endpoint": "\(base)/register", "revocation_endpoint": "\(base)/revoke",
                              "dpop_signing_alg_values_supported": ["ES256"]])
            case "/register": return (201, ["client_id": "client-1", "registration_access_token": "reg", "registration_client_uri": "\(base)/register/client-1"])
            case "/token": return token
            default: return (200, [:])
            }
        }
        let data = try JSONSerialization.data(withJSONObject: body)
        return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    func count(_ path: String, _ method: String = "POST") -> Int {
        lock.withLock { seen.filter { $0.url!.path == path && $0.httpMethod == method }.count }
    }
}

@MainActor
@Suite struct SignInStoreTests {
    let issuer = URL(string: "https://masks.example.com")!
    let answers = Answers()
    let vault = MemoryVault()

    func store(_ present: SignInStore.Present? = nil) -> SignInStore {
        SignInStore(app: "Catalog", redirectURI: URL(string: "catalog://callback")!, transport: answers, vault: vault, approvals: false,
                    present: present ?? { url, _ in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
            return URL(string: "catalog://callback?code=c&state=\(state)&iss=https://masks.example.com")!
        })
    }

    func until(_ done: () -> Bool) async {
        for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func signingInHoldsASessionTiedToTheDeviceAndANewStoreRestoresIt() async throws {
        let store = store()

        let session = await store.signIn(SignInPlan(issuer: issuer, scopes: ["app:read"]))

        #expect(await session?.isDPoP == true)
        #expect(store.account?.client.clientId == "client-1")
        #expect(!store.busy)
        #expect(self.store().session != nil)
    }

    @Test func theAppOpensTheSessionBeforeTheSignInEnds() async throws {
        let store = store()
        var opened: Session?
        var stored = false

        let session = await store.signIn {
            SignInPlan(issuer: issuer, scopes: ["app:read"])
        } opened: { held in
            #expect(store.busy)
            stored = (try? vault.read()) != nil
            opened = held
        }

        #expect(session != nil)
        #expect(opened === session)
        #expect(stored)
    }

    @Test func aSessionTheAppCannotOpenIsSignedOut() async throws {
        let store = store()

        let session = await store.signIn {
            SignInPlan(issuer: issuer, scopes: ["app:read"])
        } opened: { _ in
            throw MasksError.keychain(-34)
        }

        #expect(session == nil)
        #expect(store.session == nil)
        #expect(store.failure != nil)
        #expect(try vault.read() == nil)
        #expect(answers.count("/revoke") == 1)
        #expect(answers.count("/register/client-1", "DELETE") == 1)
    }

    @Test func closingThePageChangesNothingAndLeavesNoClientBehind() async {
        let store = store { _, _ in throw MasksError.signInCancelled }

        await store.signIn(SignInPlan(issuer: issuer, scopes: ["app:read"]))

        #expect(store.session == nil)
        #expect(store.failure == nil)
        #expect(answers.count("/register/client-1", "DELETE") == 1)
    }

    @Test func aFailureIsSaidInPlainWords() async {
        answers.token = (400, ["error": "invalid_grant", "error_description": "that code has expired"])
        let store = store()

        await store.signIn(SignInPlan(issuer: issuer, scopes: ["app:read"]))

        #expect(store.failure == "masks did not issue a token. that code has expired (invalid_grant)")
        #expect(store.session == nil)
    }

    @Test func signingOutForgetsTheAccount() async throws {
        let store = store()
        await store.signIn(SignInPlan(issuer: issuer, scopes: ["app:read"]))

        await store.signOut()

        #expect(store.session == nil)
        #expect(store.account == nil)
        #expect(try vault.read() == nil)
        #expect(answers.count("/revoke") == 1)
        #expect(answers.count("/register/client-1", "DELETE") == 1)
    }

    @Test func aSignInMasksEndedShowsAsSignedOut() async throws {
        var expired = Account.held
        expired.tokens.expiresAt = .distantPast
        try expired.store(in: vault)
        answers.token = (400, ["error": "invalid_grant"])
        let store = store()
        try await Task.sleep(for: .milliseconds(50))

        await #expect(throws: MasksError.signedOut) { try await store.session?.accessToken() }
        await until { store.session == nil }

        #expect(store.session == nil)
        #expect(store.failure == "You were signed out. Sign in again.")
    }

    @Test func gainingAScopeTheAccountCannotHaveKeepsTheSignIn() async throws {
        let store = store()
        await store.signIn(SignInPlan(issuer: issuer, scopes: ["app:read"]))

        await #expect(throws: (any Error).self) { try await store.gain(["app:admin"], reason: "Manage") }

        #expect(store.session != nil)
        #expect(!store.busy)
    }

    @Test func initialsComeFromTheNameThenTheUsernameThenTheEmail() {
        #expect(PersonBadge.initials(of: Person(subject: "1", name: "Ada Lovelace")) == "AL")
        #expect(PersonBadge.initials(of: Person(subject: "1", email: "grace@example.com")) == "G")
        #expect(PersonBadge.initials(of: nil) == nil)
        #expect(PersonBadge.sized(URL(string: "https://a.example/p?size=1&v=2")!).absoluteString == "https://a.example/p?v=2&size=128")
    }
}

extension Account {
    static let held = Account(
        issuer: Issuer(issuer: URL(string: "https://masks.example.com")!, authorizationEndpoint: URL(string: "https://masks.example.com/authorize")!,
                       tokenEndpoint: URL(string: "https://masks.example.com/token")!),
        client: Client(clientId: "client-1"), scopes: ["app:read"],
        tokens: Tokens(accessToken: "access-1", refreshToken: "refresh-1", expiresAt: .distantFuture))
}
