import Foundation

public struct Client: Codable, Sendable, Equatable {
    public let clientId: String
    public let registrationAccessToken: String?
    public let registrationClientUri: URL?
    public let scope: String?

    public init(clientId: String, registrationAccessToken: String? = nil, registrationClientUri: URL? = nil, scope: String? = nil) {
        self.clientId = clientId
        self.registrationAccessToken = registrationAccessToken
        self.registrationClientUri = registrationClientUri
        self.scope = scope
    }
}

struct Registered: Decodable {
    let scope: String?

    func allowed(of scopes: [String]) -> [String] {
        guard let scope else { return scopes }

        let held = Set(scope.split(separator: " ").map(String.init))
        return scopes.filter(held.contains)
    }
}

public struct Registration: Sendable {
    let transport: Transport

    public init(transport: Transport = URLSessionTransport()) {
        self.transport = transport
    }

    public static let grantTypes = ["authorization_code", "refresh_token"]

    public func register(with issuer: Issuer, name: String, redirectURI: URL, scopes: [String],
                         grantTypes: [String] = Registration.grantTypes, dpop: Bool = false) async throws -> Client {
        guard let endpoint = issuer.registrationEndpoint else {
            throw MasksError.registrationRefused("Dynamic registration is off in masks. A manager turns it on under Settings, then General.")
        }

        var metadata: [String: Any] = [
            "client_name": name,
            "redirect_uris": [redirectURI.absoluteString],
            "token_endpoint_auth_method": "none",
            "grant_types": grantTypes,
            "response_types": ["code"],
            "application_type": "native",
            "scope": scopes.joined(separator: " "),
        ]
        if dpop { metadata["dpop_bound_access_tokens"] = true }
        let body = try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])

        do {
            return try await transport.json(.json(endpoint, method: "POST", body: body))
        } catch MasksError.unexpectedStatus(_, let why) {
            throw MasksError.registrationRefused(why)
        }
    }

    public func widen(_ client: Client, scopes: [String], grantTypes: [String] = Registration.grantTypes) async throws -> [String] {
        guard let uri = client.registrationClientUri, let token = client.registrationAccessToken else { return scopes }

        let metadata: [String: Any] = ["scope": scopes.joined(separator: " "), "grant_types": grantTypes]
        let body = try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])
        var request = URLRequest.json(uri, method: "PUT", body: body)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw MasksError.registrationRefused(OAuthFailure.describe(data))
        }

        return (try? JSON.decoder.decode(Registered.self, from: data))?.allowed(of: scopes) ?? scopes
    }

    public func unregister(_ client: Client) async {
        guard let uri = client.registrationClientUri, let token = client.registrationAccessToken else { return }

        var request = URLRequest.json(uri, method: "DELETE")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        _ = try? await transport.send(request)
    }
}
