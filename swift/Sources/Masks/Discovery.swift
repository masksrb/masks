import Foundation

public struct Issuer: Codable, Sendable, Equatable {
    public let issuer: URL
    public let authorizationEndpoint: URL
    public let tokenEndpoint: URL
    public let registrationEndpoint: URL?
    public let revocationEndpoint: URL?
    public let sessionTransferEndpoint: URL?
    public let approvalKeyEndpoint: URL?
    public let endSessionEndpoint: URL?
    public let userinfoEndpoint: URL?
    public let jwksUri: URL?
    public let authorizationResponseIssParameterSupported: Bool?
    public let codeChallengeMethodsSupported: [String]?
    public let scopesSupported: [String]?
    public let dpopSigningAlgValuesSupported: [String]?

    public init(issuer: URL, authorizationEndpoint: URL, tokenEndpoint: URL, registrationEndpoint: URL? = nil,
                revocationEndpoint: URL? = nil, endSessionEndpoint: URL? = nil, userinfoEndpoint: URL? = nil,
                jwksUri: URL? = nil, authorizationResponseIssParameterSupported: Bool? = nil,
                codeChallengeMethodsSupported: [String]? = nil, scopesSupported: [String]? = nil,
                sessionTransferEndpoint: URL? = nil, approvalKeyEndpoint: URL? = nil,
                dpopSigningAlgValuesSupported: [String]? = nil) {
        self.issuer = issuer
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.registrationEndpoint = registrationEndpoint
        self.revocationEndpoint = revocationEndpoint
        self.sessionTransferEndpoint = sessionTransferEndpoint
        self.approvalKeyEndpoint = approvalKeyEndpoint
        self.endSessionEndpoint = endSessionEndpoint
        self.userinfoEndpoint = userinfoEndpoint
        self.jwksUri = jwksUri
        self.authorizationResponseIssParameterSupported = authorizationResponseIssParameterSupported
        self.codeChallengeMethodsSupported = codeChallengeMethodsSupported
        self.scopesSupported = scopesSupported
        self.dpopSigningAlgValuesSupported = dpopSigningAlgValuesSupported
    }

    public var supportsDPoP: Bool {
        dpopSigningAlgValuesSupported?.contains(Proof.algorithm) == true
    }
}

public struct ResourceMetadata: Codable, Sendable, Equatable {
    public let resource: URL
    public let authorizationServers: [URL]
    public let scopesSupported: [String]?
    public let dpopSigningAlgValuesSupported: [String]?

    public init(resource: URL, authorizationServers: [URL], scopesSupported: [String]? = nil,
                dpopSigningAlgValuesSupported: [String]? = nil) {
        self.resource = resource
        self.authorizationServers = authorizationServers
        self.scopesSupported = scopesSupported
        self.dpopSigningAlgValuesSupported = dpopSigningAlgValuesSupported
    }

    public var supportsDPoP: Bool {
        dpopSigningAlgValuesSupported?.contains(Proof.algorithm) == true
    }
}

public struct Discovery: Sendable {
    public static let identityScopes = ["openid", "profile", "email", "offline_access"]

    let transport: Transport

    public init(transport: Transport = URLSessionTransport()) {
        self.transport = transport
    }

    public func issuer(_ url: URL) async throws -> Issuer {
        for path in ["openid-configuration", "oauth-authorization-server"] {
            let request = URLRequest.json(url.appending(path: ".well-known/\(path)"), method: "GET")

            guard let found: Issuer = try? await transport.json(request) else { continue }

            guard IDToken.trimmed(found.issuer.absoluteString) == IDToken.trimmed(url.absoluteString) else {
                throw MasksError.otherIssuer(expected: url, found: found.issuer.absoluteString)
            }

            return found
        }

        throw MasksError.issuerUnreachable(url)
    }

    public func resource(at origin: URL, path: String? = nil) async throws -> ResourceMetadata {
        var url = origin.appending(path: ".well-known/oauth-protected-resource")
        if let path, !path.isEmpty { url = url.appending(path: path.trimmingPrefix("/")) }

        do {
            let found: ResourceMetadata = try await transport.json(.json(url, method: "GET"))

            guard !found.authorizationServers.isEmpty else { throw MasksError.resourceUnreachable(origin) }

            return found
        } catch MasksError.unexpectedStatus, MasksError.decoding {
            throw MasksError.resourceUnreachable(origin)
        }
    }

    public static func scopes(for resource: ResourceMetadata) -> [String] {
        identityScopes + (resource.scopesSupported ?? []).filter { !identityScopes.contains($0) }
    }
}
