import CryptoKit
import Foundation
import Security

public struct DeviceKey: Codable, Sendable, Equatable {
    enum Kind: String, Codable {
        case enclave
        case software
    }

    let kind: Kind
    let data: Data

    public static func make() throws -> DeviceKey {
        guard SecureEnclave.isAvailable else { return software() }

        var problem: Unmanaged<CFError>?
        guard let control = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, &problem),
            let key = try? SecureEnclave.P256.Signing.PrivateKey(accessControl: control)
        else { throw MasksError.deviceKeyUnavailable }

        return DeviceKey(kind: .enclave, data: key.dataRepresentation)
    }

    static func software() -> DeviceKey {
        DeviceKey(kind: .software, data: P256.Signing.PrivateKey().rawRepresentation)
    }

    var publicKey: P256.Signing.PublicKey {
        get throws {
            switch kind {
            case .enclave: try enclave.publicKey
            case .software: try P256.Signing.PrivateKey(rawRepresentation: data).publicKey
            }
        }
    }

    func sign(_ message: Data) throws -> Data {
        do {
            switch kind {
            case .enclave: return try enclave.signature(for: message).rawRepresentation
            case .software: return try P256.Signing.PrivateKey(rawRepresentation: data).signature(for: message).rawRepresentation
            }
        } catch {
            throw MasksError.deviceKeyUnavailable
        }
    }

    private var enclave: SecureEnclave.P256.Signing.PrivateKey {
        get throws {
            do {
                return try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: data)
            } catch {
                throw MasksError.deviceKeyUnavailable
            }
        }
    }

    var jwk: [String: String] {
        get throws { try publicKey.jwk }
    }

    public var thumbprint: String {
        get throws {
            let canonical = try JSONSerialization.data(withJSONObject: jwk, options: [.sortedKeys, .withoutEscapingSlashes])
            return Data(SHA256.hash(data: canonical)).base64url
        }
    }
}

extension P256.Signing.PublicKey {
    var jwk: [String: String] {
        let point = x963Representation
        return ["kty": "EC", "crv": "P-256", "x": point.dropFirst().prefix(32).base64url, "y": point.dropFirst(33).base64url]
    }
}
