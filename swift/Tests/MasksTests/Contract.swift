import CryptoKit
import Foundation
import Security
@testable import Masks

enum Contract {
    static let issuer = "https://masks.contract.test"

    nonisolated(unsafe) static let tokens: [String: Any] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "test/contract/tokens.json")

        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()

    nonisolated(unsafe) static let errors: [String: Any] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "test/contract/errors.json")

        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()

    static var clientId: String { tokens["client_id"] as! String }
    static var jwks: [String: Any] { tokens["jwks"] as! [String: Any] }
    static var keys: [String: [String: String]] { tokens["keys"] as! [String: [String: String]] }

    static func unavailable(_ held: [String: Any]) -> Bool {
        held["needs"] as? String == IDToken.postQuantum && !JWK.postQuantumAvailable
    }

    static var publishedKeys: [JWK] {
        let data = try! JSONSerialization.data(withJSONObject: jwks)
        return try! JSON.decoder.decode(JWKS.self, from: data).keys
    }

    static func placed(_ value: Any) -> Any {
        switch value {
        case let text as String:
            return text.replacingOccurrences(of: "{issuer}", with: issuer)
                .replacingOccurrences(of: "{client_id}", with: clientId)
                .replacingOccurrences(of: "{resource}", with: tokens["resource"] as! String)
        case let many as [Any]:
            return many.map(placed)
        case let object as [String: Any]:
            return object.mapValues(placed)
        default:
            return value
        }
    }

    static func merged(_ base: [String: Any], _ overrides: [String: Any]?) -> [String: Any] {
        var held = base
        for (name, value) in overrides ?? [:] {
            held[name] = value is NSNull ? nil : value
        }
        return held
    }

    static func sign(header: [String: Any], claims: [String: Any], key name: String) -> String {
        let signing = "\(encoded(header)).\(encoded(claims))"
        let key = keys[name]!
        let bytes = { (field: String) in Data(base64url: key[field]!)! }

        if key["kty"] == "AKP" {
            #if compiler(>=6.2)
            if #available(macOS 26, iOS 26, *) {
                let privateKey = try! MLDSA65.PrivateKey(seedRepresentation: bytes("priv"), publicKey: nil)
                return "\(signing).\(try! privateKey.signature(for: Data(signing.utf8)).base64url)"
            }
            #endif

            return "\(signing).\(Data("unsigned".utf8).base64url)"
        }

        if key["crv"] == "P-384" {
            let privateKey = try! P384.Signing.PrivateKey(rawRepresentation: bytes("d"))
            return "\(signing).\(try! privateKey.signature(for: Data(signing.utf8)).rawRepresentation.base64url)"
        }

        if key["kty"] == "EC" {
            let privateKey = try! P256.Signing.PrivateKey(rawRepresentation: bytes("d"))
            return "\(signing).\(try! privateKey.signature(for: Data(signing.utf8)).rawRepresentation.base64url)"
        }

        let der = DER.sequence([DER.integer(Data([0]))] + ["n", "e", "d", "p", "q", "dp", "dq", "qi"].map { DER.integer(bytes($0)) })
        let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate]
        let privateKey = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil)!
        let signature = SecKeyCreateSignature(privateKey, .rsaSignatureMessagePKCS1v15SHA256, Data(signing.utf8) as CFData, nil)! as Data

        return "\(signing).\(signature.base64url)"
    }

    static func encoded(_ value: [String: Any]) -> String {
        try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]).base64url
    }

    static func token(for held: [String: Any], now: Date = .now) -> String {
        if let raw = held["raw"] as? String { return raw }

        let base = (tokens["tokens"] as! [String: [String: [String: Any]]])[held["token"] as! String]!
        let header = merged(base["header"]!, held["header"] as? [String: Any])
        var claims = placed(merged(base["claims"]!, held["claims"] as? [String: Any])) as! [String: Any]
        for name in tokens["times"] as! [String] {
            if let offset = claims[name] as? NSNumber { claims[name] = Int(now.timeIntervalSince1970) + offset.intValue }
        }

        return sign(header: header, claims: claims, key: held["key"] as? String ?? "signing")
    }

    static func failure(_ key: String, _ values: [String]) -> (code: String, description: String) {
        let held = (errors["failures"] as! [String: [String: Any]])[key]!
        var description = held["description"] as! String
        for value in values {
            let open = description.range(of: "{")!
            let close = description[open.upperBound...].range(of: "}")!
            description.replaceSubrange(open.lowerBound..<close.upperBound, with: value)
        }
        return (held["code"] as? String ?? "", description)
    }
}
