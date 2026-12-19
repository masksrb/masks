import Foundation

public actor Session {
    public static let refreshMargin: TimeInterval = 60

    public private(set) var account: Account

    let transport: Transport
    let vault: Vault
    private var refreshing: Task<Tokens, Error>?
    private var held: Keys?

    private var keys: Keys {
        if let held, held.issuer == account.issuer { return held }

        let made = Keys(issuer: account.issuer, transport: transport)
        held = made
        return made
    }

    public init(account: Account, transport: Transport = URLSessionTransport(), vault: Vault = Keychain()) {
        self.account = account
        self.transport = transport
        self.vault = vault
    }

    public static func restore(transport: Transport = URLSessionTransport(), vault: Vault = Keychain()) -> Session? {
        guard let account = try? Account.stored(in: vault) else { return nil }

        return Session(account: account, transport: transport, vault: vault)
    }

    public func accessToken() async throws -> String {
        if account.tokens.expires(within: Self.refreshMargin) {
            return try await refresh().accessToken
        }

        return account.tokens.accessToken
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var (data, response) = try await authorized(request)

        if response.statusCode == 401 {
            _ = try await refresh()
            (data, response) = try await authorized(request)
        }

        if response.statusCode == 401 {
            throw signedOut()
        }

        return (data, response)
    }

    public func introduce() async -> Person? {
        guard let known = account.person, known.bare, let token = try? await accessToken() else { return account.person }

        let person = await Userinfo.filled(known, issuer: account.issuer, accessToken: token, transport: transport)
        if person != known {
            account.person = person
            try? account.store(in: vault)
        }

        return person
    }

    public func transferSession() async throws -> String {
        guard let refreshToken = account.tokens.refreshToken else { throw signedOut() }

        let endpoint = account.issuer.sessionTransferEndpoint ?? account.issuer.issuer.appending(path: "session_transfer")
        let request = URLRequest.form(endpoint, fields: [
            ("refresh_token", refreshToken),
            ("client_id", account.client.clientId),
        ])

        do {
            let transfer: SessionTransfer = try await transport.json(request)
            return transfer.sessionTransferToken
        } catch MasksError.unexpectedStatus(_, let why) {
            throw MasksError.tokenRefused(why)
        }
    }

    public func holds(_ scopes: [String]) -> Bool {
        Set(scopes).isSubset(of: account.tokens.scopes)
    }

    public func beginUpgrade(to scopes: [String], redirectURI: URL, maxAge: TimeInterval? = nil) async throws -> Upgrade {
        let wanted = account.scopes + scopes.filter { !account.scopes.contains($0) }

        if wanted != account.scopes {
            try await Registration(transport: transport).widen(account.client, scopes: wanted)
        }

        let transfer = try? await transferSession()
        let pending = Authorization(transport: transport, vault: vault).begin(
            issuer: account.issuer, client: account.client, redirectURI: redirectURI, scopes: wanted, resource: account.resource,
            maxAge: maxAge, loginHint: account.person?.nickname ?? account.person?.email, sessionTransferToken: transfer, keepsClient: true)

        return Upgrade(pending: pending, carriesSession: transfer != nil)
    }

    @discardableResult
    public func finishUpgrade(_ upgrade: Upgrade, callback: URL) async throws -> Account {
        let gained = try await Authorization(transport: transport, vault: vault).redeem(upgrade.pending, callback: callback)

        guard let known = account.person?.subject, gained.person?.subject == known else {
            await revoke(gained)
            throw MasksError.otherPerson
        }

        return try await adopt(gained)
    }

    func adopt(_ gained: Account) async throws -> Account {
        _ = try? await refreshing?.value

        let spent = account
        try gained.store(in: vault)
        account = gained
        await revoke(spent)

        return gained
    }

    private func revoke(_ held: Account) async {
        guard let refreshToken = held.tokens.refreshToken, let revoke = held.issuer.revocationEndpoint else { return }

        _ = try? await transport.send(.form(revoke, fields: [
            ("token", refreshToken),
            ("token_type_hint", "refresh_token"),
            ("client_id", held.client.clientId),
        ]))
    }

    public func signOut() async {
        await revoke(account)
        await Registration(transport: transport).unregister(account.client)
        try? vault.erase()
    }

    private func authorized(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var sent = request
        sent.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")

        return try await transport.send(sent)
    }

    private func refreshedElsewhere() -> Account? {
        guard let stored = try? Account.stored(in: vault), stored.client.clientId == account.client.clientId,
              stored.tokens.accessToken != account.tokens.accessToken,
              !stored.tokens.expires(within: Self.refreshMargin)
        else { return nil }

        return stored
    }

    private func meet(_ idToken: String, accessToken: String) async throws {
        guard account.issuer.jwksUri != nil else { return }

        var person: Person
        do {
            person = try await keys.verify(idToken, audience: account.client.clientId, nonce: nil, accessToken: accessToken, maxAge: nil)
        } catch MasksError.unavailable {
            return
        } catch {
            throw signedOut()
        }

        if let known = account.person, known.subject != person.subject { throw signedOut() }

        if let known = account.person { person = person.filled(from: known) }
        person = await Userinfo.filled(person, issuer: account.issuer, accessToken: accessToken, transport: transport)

        if account.person != person {
            account.person = person
            try account.store(in: vault)
        }
    }

    private func signedOut() -> MasksError {
        try? vault.erase()
        account.tokens = Tokens(accessToken: "", expiresAt: .distantPast)
        return .signedOut
    }

    private func refresh() async throws -> Tokens {
        if let refreshing { return try await refreshing.value }

        let task = Task<Tokens, Error> {
            if let fresher = refreshedElsewhere() {
                account = fresher
                return fresher.tokens
            }

            guard let refreshToken = account.tokens.refreshToken else {
                throw signedOut()
            }

            var fields = [
                ("grant_type", "refresh_token"),
                ("refresh_token", refreshToken),
                ("client_id", account.client.clientId),
            ]
            if let resource = account.resource { fields.append(("resource", resource.absoluteString)) }

            do {
                let issued: TokenResponse = try await transport.json(.form(account.issuer.tokenEndpoint, fields: fields))
                guard account.tokens.refreshToken == refreshToken else { return account.tokens }

                let tokens = issued.tokens(keeping: account.tokens)
                account.tokens = tokens
                try account.store(in: vault)

                if let idToken = issued.idToken {
                    try await meet(idToken, accessToken: tokens.accessToken)
                }

                return tokens
            } catch MasksError.unexpectedStatus(let status, let why) {
                guard account.tokens.refreshToken == refreshToken else { return account.tokens }

                if status == 400 || status == 401 {
                    throw signedOut()
                }
                throw MasksError.tokenRefused(why)
            }
        }

        refreshing = task
        defer { refreshing = nil }

        return try await task.value
    }
}

public struct Upgrade: Sendable, Equatable {
    public let pending: Authorization.Pending
    public let carriesSession: Bool

    public var url: URL { pending.url }
}

struct SessionTransfer: Decodable {
    let sessionTransferToken: String
}
