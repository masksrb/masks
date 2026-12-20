import Foundation

public protocol Transport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: Transport {
    let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request, delegate: CarefulRedirects())

        guard let http = response as? HTTPURLResponse else { throw MasksError.notHTTP }

        return (data, http)
    }
}

final class CarefulRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        Self.follows(task.originalRequest, to: request) ? request : nil
    }

    static func follows(_ original: URLRequest?, to next: URLRequest) -> Bool {
        guard let original, let from = original.url, let to = next.url else { return false }
        let secret = original.value(forHTTPHeaderField: "Authorization") != nil || original.value(forHTTPHeaderField: "DPoP") != nil
            || (original.httpMethod ?? "GET") != "GET"

        return !secret || (from.scheme == to.scheme && from.host == to.host && from.port == to.port)
    }
}

public extension Transport {
    func json<T: Decodable>(_ request: URLRequest, as type: T.Type = T.self) async throws -> T {
        let (data, response) = try await send(request)

        guard (200..<300).contains(response.statusCode) else {
            throw MasksError.unexpectedStatus(response.statusCode, OAuthFailure.describe(data))
        }

        do {
            return try JSON.decoder.decode(T.self, from: data)
        } catch {
            throw MasksError.decoding(String(describing: error))
        }
    }
}

struct OAuthFailure: Decodable {
    let error: String
    let errorDescription: String?

    var described: String {
        errorDescription.map { "\($0) (\(error))" } ?? error
    }

    static func parse(_ data: Data) -> OAuthFailure? {
        try? JSON.decoder.decode(OAuthFailure.self, from: data)
    }

    static func describe(_ data: Data) -> String {
        parse(data)?.described ?? String(decoding: data.prefix(200), as: UTF8.self)
    }
}

public enum JSON {
    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)

            guard let date = Timestamp.parse(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "\(text) is not a timestamp"))
            }

            return date
        }
        return decoder
    }()

    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Timestamp.format(date))
        }
        return encoder
    }()
}

enum Timestamp {
    static func format(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        return formatter.string(from: date)
    }

    static func parse(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        return plain.date(from: text) ?? fractional.date(from: text)
    }
}

enum Form {
    static func encode(_ fields: [(String, String)]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")

        return fields.map { key, value in
            let escaped = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(key)=\(escaped)"
        }.joined(separator: "&").data(using: .utf8) ?? Data()
    }

    static func decode(_ data: Data) -> [String: String] {
        var components = URLComponents()
        components.percentEncodedQuery = String(decoding: data, as: UTF8.self)

        return Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }
}

public extension URLRequest {
    static func json(_ url: URL, method: String, body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    static func form(_ url: URL, fields: [(String, String)]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Form.encode(fields)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}
