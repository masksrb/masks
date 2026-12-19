import CryptoKit
import Foundation
import LocalAuthentication
import Security

public protocol Approver: Sendable {
    var publicKey: Data? { get }

    func make() throws -> Data
    func sign(_ message: Data, reason: String) async throws -> Data
    func forget()
}

public struct BiometricApprover: Approver {
    #if targetEnvironment(simulator)
    static let protection: SecAccessControlCreateFlags = [.privateKeyUsage]
    #else
    static let protection: SecAccessControlCreateFlags = [.privateKeyUsage, .biometryCurrentSet]
    #endif

    let vault: Vault

    public init(vault: Vault) {
        self.vault = vault
    }

    public static var available: Bool {
        SecureEnclave.isAvailable && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    public var publicKey: Data? {
        (try? key())?.publicKey.x963Representation
    }

    public func make() throws -> Data {
        var problem: Unmanaged<CFError>?
        guard Self.available, let control = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, Self.protection, &problem)
        else { throw MasksError.approvalUnavailable }

        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: control)
        try vault.write(key.dataRepresentation)

        return key.publicKey.x963Representation
    }

    public func sign(_ message: Data, reason: String) async throws -> Data {
        let context = LAContext()
        context.localizedReason = reason

        guard let key = try key(with: context) else { throw MasksError.approvalUnavailable }

        return try await Task.detached {
            do {
                #if targetEnvironment(simulator)
                try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
                #endif
                return try key.signature(for: message).rawRepresentation
            } catch let error as LAError where [.userCancel, .systemCancel, .appCancel].contains(error.code) {
                throw MasksError.approvalCancelled
            } catch {
                throw Self.cancelled(error) ? MasksError.approvalCancelled : MasksError.approvalUnavailable
            }
        }.value
    }

    public func forget() {
        try? vault.erase()
    }

    private func key(with context: LAContext? = nil) throws -> SecureEnclave.P256.Signing.PrivateKey? {
        try vault.read().map { try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: $0, authenticationContext: context) }
    }

    private static func cancelled(_ error: Error) -> Bool {
        let found = error as NSError

        if found.domain == LAError.errorDomain { return found.code == LAError.userCancel.rawValue }
        if found.domain == NSOSStatusErrorDomain { return found.code == Int(errSecUserCanceled) }

        return (found.userInfo[NSUnderlyingErrorKey] as? Error).map(cancelled) ?? false
    }
}

struct ApprovalAssertion {
    static let scope = "masks:approve"
    static let grantType = "urn:masks:params:oauth:grant-type:approval"

    let account: Account
    let refreshToken: String
    let scopes: [String]
    let publicKey: Data
    var introducesKey = false

    func signed(by approver: Approver, reason: String) async throws -> String {
        var header: [String: Any] = ["alg": "ES256", "typ": "masks-approval+jwt"]
        if introducesKey { header["jwk"] = jwk }

        let claims: [String: Any] = [
            "iss": account.client.clientId,
            "aud": IDToken.trimmed(account.issuer.issuer.absoluteString),
            "iat": Int(Date.now.timeIntervalSince1970),
            "jti": Random.base64url(bytes: 16),
            "rth": Data(SHA256.hash(data: Data(refreshToken.utf8))).base64url,
            "scope": scopes.joined(separator: " "),
        ]
        let parts = try [header, claims].map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]).base64url }
        let message = parts.joined(separator: ".")

        return "\(message).\(try await approver.sign(Data(message.utf8), reason: reason).base64url)"
    }

    private var jwk: [String: String] {
        ["kty": "EC", "crv": "P-256", "x": publicKey.dropFirst().prefix(32).base64url, "y": publicKey.dropFirst(33).base64url]
    }
}
