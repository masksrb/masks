import CryptoKit
import Foundation
import Security

public struct JWK: Codable, Sendable, Equatable {
    public let kty: String
    public let kid: String?
    public let alg: String?
    public let n: String?
    public let e: String?
    public let crv: String?
    public let x: String?
    public let y: String?
    public let pub: String?

    public init(kty: String, kid: String? = nil, alg: String? = nil, n: String? = nil, e: String? = nil,
                crv: String? = nil, x: String? = nil, y: String? = nil, pub: String? = nil) {
        self.kty = kty
        self.kid = kid
        self.alg = alg
        self.n = n
        self.e = e
        self.crv = crv
        self.x = x
        self.y = y
        self.pub = pub
    }

    func verifies(_ signature: Data, of message: Data, algorithm: String) -> Bool {
        switch (algorithm, kty) {
        case ("RS256", "RSA"):
            guard let n = n.flatMap(Data.init(base64url:)), let e = e.flatMap(Data.init(base64url:)) else { return false }

            let attributes: [String: Any] = [
                kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            ]
            guard let key = SecKeyCreateWithData(DER.sequence([DER.integer(n), DER.integer(e)]) as CFData, attributes as CFDictionary, nil)
            else { return false }

            return SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, message as CFData, signature as CFData, nil)
        case ("ES256", "EC"):
            guard crv == "P-256", let x = x.flatMap(Data.init(base64url:)), let y = y.flatMap(Data.init(base64url:)),
                  let key = try? P256.Signing.PublicKey(x963Representation: Data([0x04]) + x + y),
                  let signature = try? P256.Signing.ECDSASignature(rawRepresentation: signature)
            else { return false }

            return key.isValidSignature(signature, for: message)
        case ("ES384", "EC"):
            guard crv == "P-384", let x = x.flatMap(Data.init(base64url:)), let y = y.flatMap(Data.init(base64url:)),
                  let key = try? P384.Signing.PublicKey(x963Representation: Data([0x04]) + x + y),
                  let signature = try? P384.Signing.ECDSASignature(rawRepresentation: signature)
            else { return false }

            return key.isValidSignature(signature, for: message)
        case (IDToken.postQuantum, "AKP"):
            guard alg == IDToken.postQuantum, let pub = pub.flatMap(Data.init(base64url:)) else { return false }

            return Self.postQuantumVerifies(signature, of: message, publicKey: pub)
        default:
            return false
        }
    }

    static func postQuantumVerifies(_ signature: Data, of message: Data, publicKey: Data) -> Bool {
        #if compiler(>=6.2)
        if #available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *) {
            guard let key = try? MLDSA65.PublicKey(rawRepresentation: publicKey) else { return false }

            return key.isValidSignature(signature, for: message)
        }
        #endif

        return false
    }

    static var postQuantumAvailable: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *) { return true }
        #endif

        return false
    }
}

struct JWKS: Codable, Sendable {
    let keys: [JWK]
}

enum DER {
    static func integer(_ bytes: Data) -> Data {
        var value = Data(bytes.drop { $0 == 0 })
        if value.isEmpty || value[value.startIndex] & 0x80 != 0 { value.insert(0, at: 0) }

        return element(0x02, value)
    }

    static func sequence(_ parts: [Data]) -> Data {
        element(0x30, parts.reduce(Data(), +))
    }

    static func element(_ tag: UInt8, _ content: Data) -> Data {
        var length = Data()
        if content.count < 0x80 {
            length.append(UInt8(content.count))
        } else {
            var count = content.count
            var bytes = [UInt8]()
            while count > 0 {
                bytes.insert(UInt8(count & 0xff), at: 0)
                count >>= 8
            }
            length.append(0x80 | UInt8(bytes.count))
            length.append(contentsOf: bytes)
        }

        return Data([tag]) + length + content
    }
}

public enum IDToken {
    public static let leeway: TimeInterval = 30

    static let postQuantum = "ML-DSA-65"
    static let algorithms: Set<String> = ["RS256", "ES384", "ES256", postQuantum]
    static let required = ["iss", "sub", "aud", "exp", "iat"]
    static let times = ["exp", "iat", "nbf", "auth_time"]

    public struct Expectation: Sendable {
        public var issuer: String
        public var audience: String
        public var nonce: String?
        public var accessToken: String?
        public var maxAge: TimeInterval?
        public var leeway: TimeInterval
        public var now: Date

        public init(issuer: String, audience: String, nonce: String?, accessToken: String? = nil, maxAge: TimeInterval? = nil,
                    leeway: TimeInterval = IDToken.leeway, now: Date = .now) {
            self.issuer = issuer
            self.audience = audience
            self.nonce = nonce
            self.accessToken = accessToken
            self.maxAge = maxAge
            self.leeway = leeway
            self.now = now
        }
    }

    public static func verify(_ token: String, expecting: Expectation,
                              keyFor: @Sendable (String) async throws -> JWK) async throws -> Person {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)

        guard parts.count == 3, !parts[0].isEmpty, !parts[1].isEmpty,
              let header = object(parts[0]), let signature = Data(base64url: parts[2])
        else { throw MasksError.failure("not_a_jwt") }

        let algorithm = (header["alg"] as? String) ?? String(describing: header["alg"] ?? "none")
        guard algorithms.contains(algorithm) else { throw MasksError.failure("not_an_algorithm", algorithm) }
        guard algorithm != postQuantum || JWK.postQuantumAvailable else {
            throw MasksError.failure("algorithm_unavailable", algorithm)
        }

        if let typ = header["typ"], !(typ is NSNull) {
            let named = String(describing: typ)
            var plain = named.lowercased()
            if plain.hasPrefix("application/") { plain.removeFirst("application/".count) }

            guard plain == "jwt" else { throw MasksError.failure("wrong_type", named, "jwt") }
        }

        let key = try await keyFor(header["kid"] as? String ?? "")

        guard key.verifies(signature, of: Data("\(parts[0]).\(parts[1])".utf8), algorithm: algorithm) else {
            throw MasksError.failure("not_signed_by", expecting.issuer)
        }

        guard let claims = object(parts[1]) else { throw MasksError.failure("not_a_jwt") }

        let now = expecting.now.timeIntervalSince1970
        let leeway = expecting.leeway
        let number = { (name: String) -> Double? in
            guard let held = claims[name] as? NSNumber, CFGetTypeID(held) != CFBooleanGetTypeID() else { return nil }
            return held.doubleValue
        }

        guard trimmed(claims["iss"] as? String ?? "") == trimmed(expecting.issuer) else {
            throw MasksError.failure("other_issuer")
        }

        let audiences: [String]
        switch claims["aud"] {
        case let many as [Any]: audiences = many.map { String(describing: $0) }
        case let one as String: audiences = [one]
        default: audiences = []
        }

        guard audiences.contains(expecting.audience) else { throw MasksError.failure("other_audience") }

        let present = { (name: String) in claims[name] != nil && !(claims[name] is NSNull) }

        for name in required where !present(name) { throw MasksError.failure("missing_claims", name) }
        for name in times where present(name) && number(name) == nil { throw MasksError.failure("missing_claims", name) }

        if let exp = number("exp"), now - leeway >= exp { throw MasksError.failure("expired") }
        if let nbf = number("nbf"), nbf - leeway > now { throw MasksError.failure("not_valid_yet") }
        if let iat = number("iat"), iat - leeway > now { throw MasksError.failure("issued_in_future") }

        let azp = claims["azp"] as? String
        if audiences.count > 1 && azp == nil { throw MasksError.failure("id_token_several_audiences") }
        if let azp, azp != expecting.audience { throw MasksError.failure("id_token_other_client") }

        if let nonce = expecting.nonce, claims["nonce"] as? String != nonce {
            throw MasksError.failure("id_token_other_sign_in")
        }

        if let accessToken = expecting.accessToken, let atHash = claims["at_hash"] as? String,
           atHash != halfHash(accessToken, algorithm: algorithm) {
            throw MasksError.failure("id_token_other_access_token")
        }

        if let maxAge = expecting.maxAge {
            guard let authTime = number("auth_time"), authTime + maxAge + leeway >= now else { throw MasksError.failure("too_old") }
        }

        guard let person = Person(claims: claims) else { throw MasksError.failure("missing_claims", "sub") }

        return person
    }

    static func halfHash(_ accessToken: String, algorithm: String) -> String? {
        let bytes = Data(accessToken.utf8)

        switch algorithm {
        case "ES384": return Data(SHA384.hash(data: bytes).prefix(24)).base64url
        case "RS256", "ES256": return Data(SHA256.hash(data: bytes).prefix(16)).base64url
        default: return nil
        }
    }

    static func object(_ part: String) -> [String: Any]? {
        guard let data = Data(base64url: part) else { return nil }

        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func trimmed(_ issuer: String) -> String {
        issuer.hasSuffix("/") ? String(issuer.dropLast()) : issuer
    }
}

actor Keys {
    let issuer: Issuer
    let transport: Transport
    private var held: [JWK]?

    init(issuer: Issuer, transport: Transport) {
        self.issuer = issuer
        self.transport = transport
    }

    func key(_ kid: String) async throws -> JWK {
        if let found = held?.first(where: { $0.kid == kid }) { return found }

        guard let uri = issuer.jwksUri else {
            throw MasksError.failure("publishes_nothing", issuer.issuer.absoluteString, "jwks_uri")
        }

        let fetched: JWKS
        do {
            fetched = try await transport.json(.json(uri, method: "GET"))
        } catch {
            throw MasksError.failure("keys_unreachable", issuer.issuer.absoluteString)
        }
        held = fetched.keys

        guard let found = fetched.keys.first(where: { $0.kid == kid }) else {
            throw MasksError.failure("no_key", issuer.issuer.absoluteString, kid)
        }

        return found
    }

    func verify(_ token: String, audience: String, nonce: String?, accessToken: String?, maxAge: TimeInterval?) async throws -> Person {
        try await IDToken.verify(
            token,
            expecting: .init(issuer: issuer.issuer.absoluteString, audience: audience, nonce: nonce, accessToken: accessToken, maxAge: maxAge),
            keyFor: { kid in try await self.key(kid) }
        )
    }
}
