import CryptoKit
import Foundation

final class ProofHints: @unchecked Sendable {
    private let lock = NSLock()
    private var nonces: [String: String] = [:]
    private var offset: TimeInterval = 0

    func read(for url: URL?) -> (nonce: String?, offset: TimeInterval) {
        lock.withLock { (Self.origin(of: url).flatMap { nonces[$0] }, offset) }
    }

    func learn(from response: HTTPURLResponse, refused: Bool) {
        let nonce = response.value(forHTTPHeaderField: "DPoP-Nonce")
        let date = refused ? response.value(forHTTPHeaderField: "Date").flatMap(Self.date) : nil

        lock.withLock {
            if let nonce, let origin = Self.origin(of: response.url) { nonces[origin] = nonce }
            if let date { offset = date.timeIntervalSinceNow }
        }
    }

    private static func origin(of url: URL?) -> String? {
        url.flatMap { url in url.host().map { "\(url.scheme ?? "")://\($0):\(url.port ?? 0)" } }
    }

    private static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: text)
    }
}

struct Proof {
    static let scheme = "DPoP"
    static let algorithm = "ES256"
    static let refusals = ["invalid_dpop_proof", "use_dpop_nonce"]

    let key: DeviceKey
    let hints: ProofHints

    func signed(_ request: URLRequest, accessToken: String? = nil) throws -> URLRequest {
        guard let url = request.url, var target = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return request }
        target.query = nil
        target.fragment = nil

        let hint = hints.read(for: url)
        var claims: [String: Any] = [
            "jti": Random.base64url(bytes: 16),
            "htm": request.httpMethod ?? "GET",
            "htu": target.string ?? url.absoluteString,
            "iat": Int(Date.now.addingTimeInterval(hint.offset).timeIntervalSince1970),
        ]
        if let accessToken { claims["ath"] = Data(SHA256.hash(data: Data(accessToken.utf8))).base64url }
        if let nonce = hint.nonce { claims["nonce"] = nonce }

        let header: [String: Any] = ["alg": Self.algorithm, "typ": "dpop+jwt", "jwk": try key.jwk]
        let message = try [header, claims]
            .map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]).base64url }
            .joined(separator: ".")

        var sent = request
        sent.setValue("\(message).\(try key.sign(Data(message.utf8)).base64url)", forHTTPHeaderField: Self.scheme)
        if let accessToken { sent.setValue("\(Self.scheme) \(accessToken)", forHTTPHeaderField: "Authorization") }
        return sent
    }

    static func refused(_ data: Data, _ response: HTTPURLResponse) -> Bool {
        guard response.statusCode == 400 || response.statusCode == 401 else { return false }
        if let error = OAuthFailure.parse(data)?.error, refusals.contains(error) { return true }

        let challenge = response.value(forHTTPHeaderField: "WWW-Authenticate") ?? ""
        return refusals.contains { challenge.contains("error=\"\($0)\"") }
    }
}

struct ProvingTransport: Transport {
    let transport: Transport
    let key: DeviceKey?
    let hints: ProofHints
    var accessToken: String?

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let key else {
            var sent = request
            if let accessToken { sent.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization") }
            return try await transport.send(sent)
        }

        let proof = Proof(key: key, hints: hints)
        let (data, response) = try await transport.send(try proof.signed(request, accessToken: accessToken))
        let refused = Proof.refused(data, response)
        hints.learn(from: response, refused: refused)
        guard refused else { return (data, response) }

        let (again, answer) = try await transport.send(try proof.signed(request, accessToken: accessToken))
        guard Proof.refused(again, answer) else { return (again, answer) }

        throw MasksError.proofRefused(OAuthFailure.describe(again))
    }
}
