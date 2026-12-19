import Foundation

public struct Client: Codable, Sendable, Equatable {
    public let clientId: String
    public let registrationAccessToken: String?
    public let registrationClientUri: URL?

    public init(clientId: String, registrationAccessToken: String? = nil, registrationClientUri: URL? = nil) {
        self.clientId = clientId
        self.registrationAccessToken = registrationAccessToken
        self.registrationClientUri = registrationClientUri
    }
}

public struct Registration: Sendable {
    let transport: Transport

    public init(transport: Transport = URLSessionTransport()) {
        self.transport = transport
    }

    public static let grantTypes = ["authorization_code", "refresh_token"]

    public func register(with issuer: Issuer, name: String, redirectURI: URL, scopes: [String]) async throws -> Client {
        guard let endpoint = issuer.registrationEndpoint else {
            throw MasksError.registrationRefused("Dynamic registration is off in masks. A manager turns it on under Settings, then General.")
        }

        let metadata: [String: Any] = [
            "client_name": name,
            "redirect_uris": [redirectURI.absoluteString],
            "token_endpoint_auth_method": "none",
            "grant_types": Self.grantTypes,
            "response_types": ["code"],
            "application_type": "native",
            "scope": scopes.joined(separator: " "),
        ]
        let body = try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])

        do {
            return try await transport.json(.json(endpoint, method: "POST", body: body))
        } catch MasksError.unexpectedStatus(_, let why) {
            throw MasksError.registrationRefused(why)
        }
    }

    public func widen(_ client: Client, scopes: [String], grantTypes: [String] = Registration.grantTypes) async throws {
        guard let uri = client.registrationClientUri, let token = client.registrationAccessToken else { return }

        let metadata: [String: Any] = ["scope": scopes.joined(separator: " "), "grant_types": grantTypes]
        let body = try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])
        var request = URLRequest.json(uri, method: "PUT", body: body)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw MasksError.registrationRefused(String(decoding: data.prefix(300), as: UTF8.self))
        }
    }

    public func unregister(_ client: Client) async {
        guard let uri = client.registrationClientUri, let token = client.registrationAccessToken else { return }

        var request = URLRequest.json(uri, method: "DELETE")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        _ = try? await transport.send(request)
    }
}
