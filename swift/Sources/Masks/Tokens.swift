import Foundation

public struct Tokens: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String?
    public var idToken: String?
    public var scope: String?
    public var expiresAt: Date
    public var tokenType: String?

    public init(accessToken: String, refreshToken: String? = nil, idToken: String? = nil, scope: String? = nil, expiresAt: Date,
                tokenType: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.idToken = idToken
        self.scope = scope
        self.expiresAt = expiresAt
        self.tokenType = tokenType
    }

    public var isDPoP: Bool {
        tokenType?.caseInsensitiveCompare(Proof.scheme) == .orderedSame
    }

    public func expires(within interval: TimeInterval, now: Date = .now) -> Bool {
        expiresAt.timeIntervalSince(now) < interval
    }

    public var scopes: [String] {
        scope?.split(separator: " ").map(String.init) ?? []
    }
}

struct TokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String?
    let idToken: String?
    let scope: String?
    let expiresIn: Double?
    let tokenType: String?

    func tokens(issuedAt now: Date = .now, keeping previous: Tokens? = nil) -> Tokens {
        Tokens(
            accessToken: accessToken,
            refreshToken: refreshToken ?? previous?.refreshToken,
            idToken: idToken ?? previous?.idToken,
            scope: scope ?? previous?.scope,
            expiresAt: Date(timeIntervalSince1970: (now.timeIntervalSince1970 + (expiresIn ?? 3600)).rounded(.down)),
            tokenType: tokenType
        )
    }
}

public struct Person: Codable, Sendable, Equatable {
    public let subject: String
    public let name: String?
    public let email: String?
    public let nickname: String?
    public let picture: URL?

    public init(subject: String, name: String? = nil, email: String? = nil, nickname: String? = nil, picture: URL? = nil) {
        self.subject = subject
        self.name = name
        self.email = email
        self.nickname = nickname
        self.picture = picture
    }

    public var shown: String {
        name ?? nickname ?? email ?? subject
    }

    public var bare: Bool {
        name == nil && nickname == nil && email == nil
    }

    public func filled(from claims: [String: Any]) -> Person {
        guard let more = Person(claims: claims) else { return self }

        return filled(from: more)
    }

    public func filled(from other: Person) -> Person {
        guard other.subject == subject else { return self }

        return Person(subject: subject, name: name ?? other.name, email: email ?? other.email, nickname: nickname ?? other.nickname,
                      picture: picture ?? other.picture)
    }

    public init?(idToken: String?) {
        guard let idToken, let claims = JWT.payload(idToken) else { return nil }

        self.init(claims: claims)
    }

    init?(claims: [String: Any]) {
        guard let subject = claims["sub"] as? String else { return nil }

        self.subject = subject
        self.name = claims["name"] as? String
        self.email = claims["email"] as? String
        self.nickname = claims["preferred_username"] as? String ?? claims["nickname"] as? String
        let avatars = claims["masks:avatars"] as? [String: Any]
        self.picture = [claims["picture"], avatars?["photo"], avatars?["identicon"]]
            .lazy.compactMap { ($0 as? String).flatMap(URL.init(string:)) }
            .first { ["https", "http"].contains($0.scheme?.lowercased()) }
    }
}

public enum JWT {
    public static func payload(_ token: String) -> [String: Any]? {
        let parts = token.split(separator: ".")

        guard parts.count == 3, let data = Data(base64url: String(parts[1])) else { return nil }

        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
