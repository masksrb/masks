import Foundation
import Testing
@testable import Masks

@Suite struct TokenContractTests {
    nonisolated(unsafe) static let cases = (Contract.tokens["cases"] as! [[String: Any]]).filter { $0["token"] as? String == "id" }

    @Test(arguments: cases.map { $0["name"] as! String })
    func everyIdTokenCaseEndsAsTheContractSays(_ name: String) async throws {
        let held = Self.cases.first { $0["name"] as? String == name }!
        let expecting = Contract.merged(Contract.tokens["expecting"] as! [String: Any], held["expecting"] as? [String: Any])
        let maxAge = (expecting["max_age"] as? NSNumber)?.doubleValue ?? 0
        let keys = Contract.publishedKeys

        let verifying = {
            try await IDToken.verify(
                Contract.token(for: held),
                expecting: .init(issuer: Contract.issuer, audience: Contract.clientId, nonce: expecting["nonce"] as? String,
                                 accessToken: expecting["access_token"] as? String, maxAge: maxAge > 0 ? maxAge : nil),
                keyFor: { kid in
                    guard let key = keys.first(where: { $0.kid == kid }) else { throw MasksError.failure("no_key", Contract.issuer, kid) }
                    return key
                }
            )
        }

        let expected: Any = Contract.unavailable(held)
            ? ["failure": "algorithm_unavailable", "values": [held["needs"]!]]
            : held["outcome"]!

        if expected as? String == "ok" {
            #expect(try await verifying().subject == "person-1")
            return
        }

        let outcome = expected as! [String: Any]
        let values = (Contract.placed(outcome["values"] ?? []) as! [Any]).map { String(describing: $0) }
        let wanted = Contract.failure(outcome["failure"] as! String, values)

        await #expect(throws: MasksError.invalidToken(code: wanted.code, description: wanted.description)) {
            try await verifying()
        }
    }

    @Test func theSwiftFailureTableMatchesTheContract() {
        let failures = Contract.errors["failures"] as! [String: [String: Any]]

        #expect(Set(Failures.table.keys) == Set(failures.keys))
        for (key, held) in failures {
            #expect(Failures.table[key]?.description == held["description"] as? String)
            #expect(Failures.table[key]?.code == held["code"] as? String ?? "")
            #expect(Failures.table[key]?.kind == held["kind"] as? String)
        }
    }
}
