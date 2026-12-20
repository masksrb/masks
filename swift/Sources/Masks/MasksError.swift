import Foundation

public enum MasksError: Error, LocalizedError, Equatable, Sendable {
    case notHTTP
    case unexpectedStatus(Int, String)
    case issuerUnreachable(URL)
    case resourceUnreachable(URL)
    case registrationRefused(String)
    case signInCancelled
    case signInRefused(String)
    case stateMismatch
    case tokenRefused(String)
    case invalidToken(code: String, description: String)
    case unavailable(String)
    case otherIssuer(expected: URL, found: String)
    case signedOut
    case otherPerson
    case scopesRefused([String])
    case approvalCancelled
    case approvalUnavailable
    case deviceKeyUnavailable
    case proofRefused(String)
    case decoding(String)
    case keychain(Int32)

    public var errorDescription: String? {
        switch self {
        case .notHTTP:
            return "The server did not answer over HTTP."
        case .unexpectedStatus(let status, let body):
            return "The server answered \(status). \(body)".trimmingCharacters(in: .whitespaces)
        case .issuerUnreachable(let issuer):
            return "masks did not answer at \(issuer.absoluteString)."
        case .resourceUnreachable(let origin):
            return "\(origin.absoluteString) does not say which masks signs people in."
        case .registrationRefused(let why):
            return "masks did not let this app register. \(why)"
        case .signInCancelled:
            return "Sign-in was cancelled."
        case .signInRefused(let why):
            return "Sign-in did not finish. \(why)"
        case .stateMismatch:
            return "Sign-in did not finish. The response did not match the request. Try again."
        case .tokenRefused(let why):
            return "masks did not issue a token. \(why)"
        case .unavailable(let description):
            return "masks could not be reached: \(description). Try again."
        case .invalidToken(_, let description):
            return "masks answered with a token this app cannot trust: \(description)."
        case .otherIssuer(let expected, let found):
            return "Sign-in did not finish. The answer names \(found) as its issuer, and this app signs in with \(expected.absoluteString)."
        case .signedOut:
            return "You were signed out. Sign in again."
        case .otherPerson:
            return "Someone else signed in. Nothing changed, and you are still signed in as yourself."
        case .scopesRefused(let scopes):
            return "Your account cannot have \(scopes.joined(separator: ", ")). Ask an administrator."
        case .approvalCancelled:
            return "Nothing was approved."
        case .approvalUnavailable:
            return "This device cannot approve with Face ID or Touch ID."
        case .deviceKeyUnavailable:
            return "This device could not use the key that protects your sign-in. Sign out, then sign in again."
        case .proofRefused(let why):
            return "The server did not accept this device's proof. Check that the date and time are right in Settings. \(why)"
        case .decoding(let what):
            return "The server's answer could not be read. \(what)"
        case .keychain(let status):
            return "The keychain refused the request (\(status))."
        }
    }

    public var code: String? {
        if case .invalidToken(let code, _) = self { return code }

        return nil
    }

    static func failure(_ key: String, _ values: String...) -> MasksError {
        let (kind, code, template) = Failures.table[key] ?? ("InvalidToken", "invalid_token", key)
        var description = template
        for value in values {
            guard let open = description.range(of: "{"), let close = description[open.upperBound...].range(of: "}") else { break }
            description.replaceSubrange(open.lowerBound..<close.upperBound, with: value)
        }

        return kind == "Unavailable" ? .unavailable(description) : .invalidToken(code: code, description: description)
    }
}
