import Foundation

enum Userinfo {
    static func claims(issuer: Issuer, accessToken: String, transport: Transport) async -> [String: Any]? {
        guard let endpoint = issuer.userinfoEndpoint else { return nil }

        var request = URLRequest(url: endpoint)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await transport.send(request), (200..<300).contains(response.statusCode) else { return nil }

        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func filled(_ person: Person, issuer: Issuer, accessToken: String, transport: Transport) async -> Person {
        guard person.bare, let claims = await claims(issuer: issuer, accessToken: accessToken, transport: transport) else { return person }

        return person.filled(from: claims)
    }
}
