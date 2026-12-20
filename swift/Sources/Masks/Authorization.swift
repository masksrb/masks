import Foundation

public struct Authorization: Sendable {
    public struct Pending: Sendable, Equatable {
        public let issuer: Issuer
        public let client: Client
        public let scopes: [String]
        public let resource: URL?
        public let redirectURI: URL
        public let pkce: PKCE
        public let state: String
        public let nonce: String
        public let maxAge: TimeInterval?
        public let url: URL
        public let keepsClient: Bool
        public let key: DeviceKey?
    }

    let transport: Transport
    let vault: Vault

    public init(transport: Transport = URLSessionTransport(), vault: Vault = Keychain()) {
        self.transport = transport
        self.vault = vault
    }

    public func connect(issuer url: URL, clientName: String, redirectURI: URL, scopes: [String], resource: URL? = nil,
                        maxAge: TimeInterval? = nil, loginHint: String? = nil, approvals: Bool = false, dpop: Bool = false) async throws -> Pending {
        let issuer = try await Discovery(transport: transport).issuer(url)
        let approves = approvals && issuer.approvalKeyEndpoint != nil
        let key = dpop && issuer.supportsDPoP ? try DeviceKey.make() : nil
        let client = try await Registration(transport: transport).register(
            with: issuer, name: clientName, redirectURI: redirectURI, scopes: scopes + (approves ? [ApprovalAssertion.scope] : []),
            grantTypes: Registration.grantTypes + (approves ? [ApprovalAssertion.grantType] : []), dpop: key != nil)
        let allowed = approves ? Registered(scope: client.scope).allowed(of: [ApprovalAssertion.scope]) : []

        return try begin(issuer: issuer, client: client, redirectURI: redirectURI, scopes: scopes + allowed, resource: resource, maxAge: maxAge,
                         loginHint: loginHint, key: key)
    }

    public func begin(issuer: Issuer, client: Client, redirectURI: URL, scopes: [String], resource: URL? = nil,
                      maxAge: TimeInterval? = nil, loginHint: String? = nil, sessionTransferToken: String? = nil,
                      keepsClient: Bool = false, key: DeviceKey? = nil) throws -> Pending {
        let pkce = PKCE()
        let state = Random.base64url(bytes: 16)
        let nonce = Random.base64url(bytes: 16)

        var components = URLComponents(url: issuer.authorizationEndpoint, resolvingAgainstBaseURL: false)!
        var items = (components.queryItems ?? []) + [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: client.clientId),
            URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: nonce),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        if let resource { items.append(URLQueryItem(name: "resource", value: resource.absoluteString)) }
        if let maxAge { items.append(URLQueryItem(name: "max_age", value: String(Int(maxAge)))) }
        if let loginHint, !loginHint.isEmpty { items.append(URLQueryItem(name: "login_hint", value: loginHint)) }
        if let sessionTransferToken { items.append(URLQueryItem(name: "session_transfer_token", value: sessionTransferToken)) }
        if let key { items.append(URLQueryItem(name: "dpop_jkt", value: try key.thumbprint)) }
        components.queryItems = items

        return Pending(issuer: issuer, client: client, scopes: scopes, resource: resource, redirectURI: redirectURI,
                       pkce: pkce, state: state, nonce: nonce, maxAge: maxAge, url: components.url!, keepsClient: keepsClient, key: key)
    }

    public func finish(_ pending: Pending, callback: URL) async throws -> Account {
        let account = try await redeem(pending, callback: callback)
        try account.store(in: vault)

        return account
    }

    func redeem(_ pending: Pending, callback: URL) async throws -> Account {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }

        if let error = value("error") {
            await abandon(pending)
            throw MasksError.signInRefused(value("error_description") ?? error)
        }

        guard value("state") == pending.state, let code = value("code") else {
            await abandon(pending)
            throw MasksError.stateMismatch
        }

        let answeredBy = value("iss")
        if answeredBy != nil || pending.issuer.authorizationResponseIssParameterSupported == true,
           IDToken.trimmed(answeredBy ?? "") != IDToken.trimmed(pending.issuer.issuer.absoluteString) {
            await abandon(pending)
            throw MasksError.otherIssuer(expected: pending.issuer.issuer, found: answeredBy ?? "nobody")
        }

        var fields = [
            ("grant_type", "authorization_code"),
            ("code", code),
            ("redirect_uri", pending.redirectURI.absoluteString),
            ("client_id", pending.client.clientId),
            ("code_verifier", pending.pkce.verifier),
        ]
        if let resource = pending.resource { fields.append(("resource", resource.absoluteString)) }

        let hints = ProofHints()
        let issued: TokenResponse
        do {
            issued = try await ProvingTransport(transport: transport, key: pending.key, hints: hints).json(.form(pending.issuer.tokenEndpoint, fields: fields))
        } catch MasksError.unexpectedStatus(_, let why) {
            await abandon(pending)
            throw MasksError.tokenRefused(why)
        } catch {
            await abandon(pending)
            throw error
        }

        let tokens = issued.tokens()
        guard pending.key == nil || tokens.isDPoP else {
            await abandon(pending)
            throw MasksError.tokenRefused("It did not tie the sign-in to this device.")
        }
        var person: Person?

        if let idToken = tokens.idToken {
            do {
                let verified = try await Keys(issuer: pending.issuer, transport: transport).verify(
                    idToken, audience: pending.client.clientId, nonce: pending.nonce, accessToken: tokens.accessToken, maxAge: pending.maxAge)
                person = await Userinfo.filled(verified, issuer: pending.issuer, transport: ProvingTransport(
                    transport: transport, key: pending.key, hints: hints, accessToken: tokens.accessToken))
            } catch {
                await abandon(pending)
                throw error
            }
        } else if pending.scopes.contains("openid") {
            await abandon(pending)
            throw MasksError.failure("no_id_token")
        }

        return Account(issuer: pending.issuer, client: pending.client, scopes: pending.scopes, resource: pending.resource,
                       tokens: tokens, person: person, key: pending.key)
    }

    public func abandon(_ pending: Pending) async {
        guard !pending.keepsClient else { return }

        await Registration(transport: transport).unregister(pending.client)
    }
}
