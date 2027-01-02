import Foundation
import Masks
import Observation

public struct SignInPlan: Sendable {
    public var issuer: URL
    public var scopes: [String]
    public var resource: URL?
    public var loginHint: String?
    public var dpop: Bool
    public var clientName: String?

    public init(issuer: URL, scopes: [String], resource: URL? = nil, loginHint: String? = nil, dpop: Bool = true, clientName: String? = nil) {
        self.issuer = issuer
        self.scopes = scopes
        self.resource = resource
        self.loginHint = loginHint
        self.dpop = dpop
        self.clientName = clientName
    }
}

@MainActor
@Observable
public final class SignInStore {
    public typealias Present = @MainActor @Sendable (URL, _ ephemeral: Bool) async throws -> URL

    public private(set) var session: Session?
    public private(set) var account: Account?
    public private(set) var busy = false
    public var failure: String?

    public var person: Person? { account?.person }

    let app: String
    let clientName: String
    let redirectURI: URL
    let transport: Transport
    let vault: Vault
    let approver: Approver?
    let approvals: Bool
    let present: Present

    public init(app: String, clientName: String? = nil, redirectURI: URL, transport: Transport = URLSessionTransport(), vault: Vault = Keychain(),
                approver: Approver? = nil, approvals: Bool = BiometricApprover.available, present: Present? = nil) {
        self.app = app
        self.clientName = clientName ?? app
        self.redirectURI = redirectURI
        self.transport = transport
        self.vault = vault
        self.approver = approver
        self.approvals = approvals
        self.present = present ?? { url, ephemeral in
            try await WebAuthentication.signIn(at: url, callbackScheme: redirectURI.scheme ?? "", ephemeral: ephemeral)
        }
        restore()
    }

    public func restore() {
        hold(Session.restore(transport: transport, vault: vault, approver: approver), account: try? Account.stored(in: vault))
    }

    @discardableResult
    public func signIn(_ plan: SignInPlan) async -> Session? {
        await signIn { plan }
    }

    @discardableResult
    public func signIn(planning: () async throws -> SignInPlan, opened: (Session) async throws -> Void = { _ in }) async -> Session? {
        guard !busy else { return nil }
        busy = true
        failure = nil
        defer { busy = false }

        let authorization = Authorization(transport: transport, vault: vault)

        do {
            let plan = try await planning()
            let pending = try await authorization.connect(issuer: plan.issuer, clientName: plan.clientName ?? clientName, redirectURI: redirectURI,
                                                          scopes: plan.scopes, resource: plan.resource, loginHint: plan.loginHint,
                                                          approvals: approvals, dpop: plan.dpop)
            let callback: URL

            do {
                callback = try await present(pending.url, false)
            } catch {
                await authorization.abandon(pending)
                throw error
            }

            let account = try await authorization.finish(pending, callback: callback)
            let session = Session(account: account, transport: transport, vault: vault, approver: approver)
            hold(session, account: account)

            do {
                try await opened(session)
            } catch {
                await session.signOut()
                hold(nil, account: nil)
                throw error
            }

            if approvals { try? await session.enrollApproval(reason: "Approve new permissions for \(app) on this device") }
            await reload()
            return session
        } catch MasksError.signInCancelled {
            return nil
        } catch {
            failure = error.localizedDescription
            return nil
        }
    }

    public func gain(_ scopes: [String], reason: String) async throws {
        guard let session else { throw MasksError.signedOut }
        guard !busy else { throw MasksError.signInCancelled }
        busy = true
        defer { busy = false }

        let present = present
        try await session.gain(scopes, reason: reason, redirectURI: redirectURI, approvals: approvals) { upgrade in
            try await present(upgrade.url, upgrade.carriesSession)
        }
        await reload()
    }

    public func signOut() async {
        guard let session, !busy else { return }
        busy = true
        defer { busy = false }

        await session.signOut()
        failure = nil
        hold(nil, account: nil)
    }

    public func reload() async {
        guard let session else { return }
        _ = await session.introduce()
        let current = await session.account
        if self.session === session { account = current }
    }

    private func hold(_ session: Session?, account: Account?) {
        self.session = session
        self.account = session == nil ? nil : account
        guard let session else { return }

        Task {
            await session.onSignedOut { [weak self] in
                Task { @MainActor in self?.ended(session) }
            }
        }
    }

    private func ended(_ session: Session) {
        guard self.session === session else { return }
        failure = MasksError.signedOut.localizedDescription
        hold(nil, account: nil)
    }
}
