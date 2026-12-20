import Foundation

public struct Account: Codable, Sendable, Equatable {
    public var issuer: Issuer
    public var client: Client
    public var scopes: [String]
    public var resource: URL?
    public var tokens: Tokens
    public var person: Person?
    public var key: DeviceKey?

    public init(issuer: Issuer, client: Client, scopes: [String], resource: URL? = nil, tokens: Tokens, person: Person? = nil,
                key: DeviceKey? = nil) {
        self.issuer = issuer
        self.client = client
        self.scopes = scopes
        self.resource = resource
        self.tokens = tokens
        self.person = person
        self.key = key
    }

    public static func stored(in vault: Vault) throws -> Account? {
        guard let data = try vault.read() else { return nil }

        return try JSON.decoder.decode(Account.self, from: data)
    }

    public func store(in vault: Vault) throws {
        try vault.write(try JSON.encoder.encode(self))
    }
}
