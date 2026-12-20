import Foundation

enum Userinfo {
    static func claims(issuer: Issuer, transport: ProvingTransport) async -> [String: Any]? {
        guard let endpoint = issuer.userinfoEndpoint else { return nil }

        var request = URLRequest(url: endpoint)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await transport.send(request), (200..<300).contains(response.statusCode) else { return nil }

        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func filled(_ person: Person, issuer: Issuer, transport: ProvingTransport) async -> Person {
        guard person.bare, let claims = await claims(issuer: issuer, transport: transport) else { return person }

        return person.filled(from: claims)
    }
}
