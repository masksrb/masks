import Foundation

public actor Session {
    public static let refreshMargin: TimeInterval = 60
    public static let enrollmentWindow: TimeInterval = 15 * 60

    public private(set) var account: Account

    let transport: Transport
    let vault: Vault
    let approver: Approver
    private var refreshing: Task<Tokens, Error>?
    private var held: Keys?
    private let hints = ProofHints()
    private var told: (@Sendable () -> Void)?
    private var adopting = false
    private var spent: Set<String> = []

    private var keys: Keys {
        if let held, held.issuer == account.issuer { return held }

        let made = Keys(issuer: account.issuer, transport: transport)
        held = made
        return made
    }

    public init(account: Account, transport: Transport = URLSessionTransport(), vault: Vault = Keychain(),
                approver: Approver? = nil) {
        self.account = account
        self.transport = transport
        self.vault = vault
        self.approver = approver ?? BiometricApprover(vault: Keychain(account: "approval \(account.client.clientId)"))
    }

    public static func restore(transport: Transport = URLSessionTransport(), vault: Vault = Keychain(),
                               approver: Approver? = nil) -> Session? {
        guard let account = try? Account.stored(in: vault) else { return nil }

        return Session(account: account, transport: transport, vault: vault, approver: approver)
    }

    public func onSignedOut(_ tell: @escaping @Sendable () -> Void) {
        told = tell
    }

    public func accessToken() async throws -> String {
        if account.tokens.expires(within: Self.refreshMargin) {
            return try await refresh().accessToken
        }

        return account.tokens.accessToken
    }

    public var isDPoP: Bool { account.tokens.isDPoP }

    public func signed(_ request: URLRequest) async throws -> URLRequest {
        let token = try await accessToken()
        if let key = resourceKey { return try Proof(key: key, hints: hints).signed(request, accessToken: token) }

        var sent = request
        sent.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return sent
    }

    private var resourceKey: DeviceKey? { account.tokens.isDPoP ? account.key : nil }

    private func proving(_ key: DeviceKey?, accessToken: String? = nil) -> ProvingTransport {
        ProvingTransport(transport: transport, key: key, hints: hints, accessToken: accessToken)
    }

    public func adoptDPoP() async throws {
        guard account.key == nil, account.tokens.refreshToken != nil,
              try await Discovery(transport: transport).issuer(account.issuer.issuer).supportsDPoP
        else { return }

        adopting = true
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

        let person = await Userinfo.filled(known, issuer: account.issuer, transport: proving(resourceKey, accessToken: token))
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
            let transfer: SessionTransfer = try await proving(account.key).json(request)
            return transfer.sessionTransferToken
        } catch MasksError.unexpectedStatus(_, let why) {
            throw MasksError.tokenRefused(why)
        }
    }

    public func reach(_ resource: URL) async throws {
        while let refreshing { _ = try? await refreshing.value }
        adoptRotated()
    
        guard let refreshToken = account.tokens.refreshToken else { throw signedOut() }
    
        let task = Task<Tokens, Error> {
            defer { refreshing = nil }
    
            do {
                let issued: TokenResponse = try await proving(account.key).json(.form(account.issuer.tokenEndpoint, fields: [
                    ("grant_type", "refresh_token"),
                    ("refresh_token", refreshToken),
                    ("client_id", account.client.clientId),
                    ("resource", resource.absoluteString),
                ]))
                let tokens = issued.tokens(keeping: account.tokens)
                account.tokens = tokens
                account.resource = resource
                if tokens.refreshToken != refreshToken { spent.insert(refreshToken) }
                try account.store(in: vault)
                return tokens
            } catch MasksError.unexpectedStatus(_, let why) {
                throw MasksError.tokenRefused(why)
            }
        }
    
        refreshing = task
        _ = try await task.value
    }

    public func holds(_ scopes: [String]) -> Bool {
        Set(scopes).isSubset(of: account.tokens.scopes)
    }

    public func beginUpgrade(to scopes: [String], redirectURI: URL, maxAge: TimeInterval? = nil, approvals: Bool = false) async throws -> Upgrade {
        let issuer = approvals ? ((try? await Discovery(transport: transport).issuer(account.issuer.issuer)) ?? account.issuer) : account.issuer
        let approves = approvals && issuer.approvalKeyEndpoint != nil
        let wanted = try await widened(to: scopes + (approves ? [ApprovalAssertion.scope] : []))

        let transfer = try? await transferSession()
        let pending = try Authorization(transport: transport, vault: vault).begin(
            issuer: issuer, client: account.client, redirectURI: redirectURI, scopes: wanted, resource: account.resource,
            maxAge: maxAge, loginHint: account.person?.nickname ?? account.person?.email, sessionTransferToken: transfer, keepsClient: true,
            key: account.key)

        return Upgrade(pending: pending, carriesSession: transfer != nil)
    }

    private func widened(to scopes: [String]) async throws -> [String] {
        let added = scopes.filter { !account.scopes.contains($0) }
        guard !added.isEmpty else { return account.scopes }

        let wanted = account.scopes + added
        let approves = wanted.contains(ApprovalAssertion.scope)
        let allowed = try await Registration(transport: transport).widen(
            account.client, scopes: wanted, grantTypes: Registration.grantTypes + (approves ? [ApprovalAssertion.grantType] : []))
        let refused = added.filter { !allowed.contains($0) && $0 != ApprovalAssertion.scope }

        guard refused.isEmpty else {
            throw MasksError.registrationRefused("It does not let this app ask for \(refused.joined(separator: ", ")).")
        }

        return wanted.filter { allowed.contains($0) }
    }

    public var canApprove: Bool {
        account.issuer.approvalKeyEndpoint != nil && holds([ApprovalAssertion.scope]) && approver.publicKey != nil
    }

    private var signedInRecently: Bool {
        guard let time = account.tokens.idToken.flatMap(JWT.payload)?["auth_time"] as? Double else { return true }

        return Date.now.timeIntervalSince1970 - time < Self.enrollmentWindow
    }

    public func enrollApproval(reason: String) async throws {
        guard let endpoint = account.issuer.approvalKeyEndpoint, holds([ApprovalAssertion.scope]), signedInRecently,
              let refreshToken = account.tokens.refreshToken
        else { throw MasksError.approvalUnavailable }

        do {
            let assertion = try await ApprovalAssertion(account: account, refreshToken: refreshToken, scopes: [ApprovalAssertion.scope],
                                                        publicKey: approver.make(), introducesKey: true).signed(by: approver, reason: reason)
            let (data, response) = try await proving(account.key).send(.form(endpoint, fields: [
                ("refresh_token", refreshToken),
                ("client_id", account.client.clientId),
                ("assertion", assertion),
            ]))

            guard response.statusCode == 201 else { throw MasksError.tokenRefused(OAuthFailure.describe(data)) }
        } catch {
            approver.forget()
            throw error
        }
    }

    @discardableResult
    public func approve(_ scopes: [String], reason: String) async throws -> Account {
        guard canApprove, let publicKey = approver.publicKey else { throw MasksError.approvalUnavailable }

        let wanted = try await widened(to: scopes)
        _ = try await accessToken()
        adoptRotated()
        guard let refreshToken = account.tokens.refreshToken else { throw signedOut() }

        let assertion = try await ApprovalAssertion(account: account, refreshToken: refreshToken, scopes: scopes, publicKey: publicKey)
            .signed(by: approver, reason: reason)

        while let refreshing { _ = try await refreshing.value }
        adoptRotated()
        guard account.tokens.refreshToken == refreshToken else { return try await approve(scopes, reason: reason) }

        let task = Task<Tokens, Error> {
            defer { refreshing = nil }

            do {
                let issued: TokenResponse = try await proving(account.key).json(.form(account.issuer.tokenEndpoint, fields: [
                    ("grant_type", ApprovalAssertion.grantType),
                    ("refresh_token", refreshToken),
                    ("client_id", account.client.clientId),
                    ("scope", scopes.joined(separator: " ")),
                    ("assertion", assertion),
                ]))
                let tokens = issued.tokens(keeping: account.tokens)
                account.tokens = tokens
                account.scopes = wanted
                try account.store(in: vault)
                return tokens
            } catch MasksError.unexpectedStatus(_, let why) {
                if why.hasSuffix("(invalid_grant)") { approver.forget() }
                throw why.hasSuffix("(invalid_scope)") ? MasksError.scopesRefused(scopes) : MasksError.tokenRefused(why)
            }
        }

        refreshing = task
        _ = try await task.value

        return account
    }

    public func gain(_ scopes: [String], reason: String, redirectURI: URL, approvals: Bool = BiometricApprover.available,
                     present: @Sendable (Upgrade) async throws -> URL) async throws {
        if holds(scopes) { return }

        if canApprove {
            do {
                try await approve(scopes, reason: reason)
                return
            } catch MasksError.tokenRefused {
            } catch MasksError.approvalUnavailable {
            }
        }

        let upgrade = try await beginUpgrade(to: scopes, redirectURI: redirectURI, maxAge: approvals ? 600 : nil, approvals: approvals)
        try await finishUpgrade(upgrade, callback: try await present(upgrade))

        guard holds(scopes) else { throw MasksError.scopesRefused(scopes) }
        if approvals { try? await enrollApproval(reason: reason) }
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

    private func adoptRotated() {
        guard let stored = try? Account.stored(in: vault), stored.client.clientId == account.client.clientId,
              let refreshToken = stored.tokens.refreshToken, refreshToken != account.tokens.refreshToken, !spent.contains(refreshToken)
        else { return }

        account = stored
    }

    func adopt(_ gained: Account) async throws -> Account {
        while let refreshing { _ = try? await refreshing.value }
        adoptRotated()

        let former = account
        try gained.store(in: vault)
        account = gained
        if let refreshToken = former.tokens.refreshToken { spent.insert(refreshToken) }
        approver.forget()
        await revoke(former)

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
        approver.forget()
        await revoke(account)
        await Registration(transport: transport).unregister(account.client)
        try? vault.erase()
    }

    private func authorized(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let token = try await accessToken()

        return try await proving(resourceKey, accessToken: token).send(request)
    }

    private func refreshedElsewhere() -> Account? {
        guard let stored = try? Account.stored(in: vault), stored.client.clientId == account.client.clientId,
              stored.tokens.accessToken != account.tokens.accessToken,
              stored.tokens.refreshToken.map(spent.contains) != true,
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
        person = await Userinfo.filled(person, issuer: account.issuer, transport: proving(resourceKey, accessToken: accessToken))

        if account.person != person {
            account.person = person
            try account.store(in: vault)
        }
    }

    private func signedOut() -> MasksError {
        try? vault.erase()
        approver.forget()
        account.tokens = Tokens(accessToken: "", expiresAt: .distantPast)
        told?()
        return .signedOut
    }

    private func refresh() async throws -> Tokens {
        if let refreshing { return try await refreshing.value }

        let task = Task<Tokens, Error> {
            defer { refreshing = nil }

            if let fresher = refreshedElsewhere() {
                account = fresher
                return fresher.tokens
            }
            adoptRotated()

            guard let refreshToken = account.tokens.refreshToken else {
                throw signedOut()
            }

            var fields = [
                ("grant_type", "refresh_token"),
                ("refresh_token", refreshToken),
                ("client_id", account.client.clientId),
            ]
            if let resource = account.resource { fields.append(("resource", resource.absoluteString)) }

            let key = account.key ?? (adopting ? try? DeviceKey.make() : nil)

            do {
                let issued: TokenResponse = try await proving(key).json(.form(account.issuer.tokenEndpoint, fields: fields))
                guard account.tokens.refreshToken == refreshToken else { return account.tokens }

                let tokens = issued.tokens(keeping: account.tokens)
                account.tokens = tokens
                if tokens.refreshToken != refreshToken { spent.insert(refreshToken) }
                if tokens.isDPoP { account.key = key }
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
