import Foundation

/// `{ success, message, data }` (GlobalResponseInterceptor).
nonisolated struct APIEnvelope<T: Decodable & Sendable>: Decodable, Sendable {
    let success: Bool
    let data: T?
}

/// `{ success: false, error, message, statusCode }` (GlobalExceptionFilter).
/// Validation errors send `message` as an array.
nonisolated struct APIErrorBody: Decodable, Sendable {
    let error: String?
    let message: String
    let statusCode: Int?

    private enum CodingKeys: String, CodingKey { case error, message, statusCode }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        error = try container.decodeIfPresent(String.self, forKey: .error)
        statusCode = try container.decodeIfPresent(Int.self, forKey: .statusCode)
        if let text = try? container.decode(String.self, forKey: .message) {
            message = text
        } else if let lines = try? container.decode([String].self, forKey: .message) {
            message = lines.joined(separator: "\n")
        } else {
            message = ""
        }
    }

    static func decode(_ data: Data) -> APIErrorBody? {
        try? JSONDecoder().decode(APIErrorBody.self, from: data)
    }
}

/// For `204 No Content` and bodies the caller ignores.
nonisolated struct EmptyResponse: Decodable, Sendable {}

nonisolated enum APIError: Error, Equatable, Sendable {
    /// No tokens, or the session was revoked.
    case notSignedIn
    /// No connection (FR-073/074).
    case offline
    /// Reachable but failing (5xx after retries, refresh retries exhausted).
    case unavailable
    /// The error envelope; `code` is the backend `error` value.
    case server(statusCode: Int, code: String, message: String, body: Data)
    case invalidResponse

    var code: String? {
        if case .server(_, let code, _, _) = self { return code }
        return nil
    }

    static func isOffline(_ error: URLError) -> Bool {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
             .cannotConnectToHost, .timedOut, .dnsLookupFailed,
             .internationalRoamingOff, .dataNotAllowed, .callIsActive:
            true
        default:
            false
        }
    }
}

/// Talks to the Ciro backend directly with the watch's own session, so the
/// watch works without the phone (FR-073). A 401 triggers one refresh and one
/// retry.
nonisolated final class APIClient: Sendable {
    private let tokenStore: any TokenStore
    private let refresher: TokenRefresher
    private let session: URLSession

    init(tokenStore: any TokenStore, refresher: TokenRefresher, session: URLSession = .shared) {
        self.tokenStore = tokenStore
        self.refresher = refresher
        self.session = session
    }

    func get<T: Decodable & Sendable>(
        _ path: String, query: [URLQueryItem] = [], as type: T.Type = T.self
    ) async throws -> T {
        try await send(method: "GET", path: path, query: query, body: nil)
    }

    func post<T: Decodable & Sendable, Body: Encodable & Sendable>(
        _ path: String, body: Body, as type: T.Type = T.self
    ) async throws -> T {
        let data = try JSONEncoder().encode(body)
        return try await send(method: "POST", path: path, query: [], body: data)
    }

    func post<T: Decodable & Sendable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        try await send(method: "POST", path: path, query: [], body: nil)
    }

    private func send<T: Decodable & Sendable>(
        method: String, path: String, query: [URLQueryItem], body: Data?
    ) async throws -> T {
        guard let credentials = tokenStore.load() else { throw APIError.notSignedIn }
        var url = credentials.apiBaseUrl.appending(path: path)
        if !query.isEmpty { url = url.appending(queryItems: query) }

        var (data, status) = try await perform(
            method: method, url: url, token: credentials.accessToken, body: body)

        if status == 401 {
            let token = try await freshAccessToken(replacing: credentials.accessToken)
            (data, status) = try await perform(method: method, url: url, token: token, body: body)
        }

        guard (200..<300).contains(status) else {
            let parsed = APIErrorBody.decode(data)
            throw APIError.server(
                statusCode: status,
                code: parsed?.error ?? "HTTP_\(status)",
                message: parsed?.message ?? "",
                body: data)
        }

        if data.isEmpty || T.self == EmptyResponse.self, let empty = EmptyResponse() as? T {
            return empty
        }
        guard let envelope = try? APICoding.decoder().decode(APIEnvelope<T>.self, from: data),
              let value = envelope.data
        else { throw APIError.invalidResponse }
        return value
    }

    private func freshAccessToken(replacing used: String) async throws -> String {
        // Another request may already have refreshed while this one was in flight.
        if let current = tokenStore.load()?.accessToken, current != used {
            return current
        }
        do {
            return try await refresher.refresh()
        } catch TokenRefreshError.unavailable {
            throw APIError.unavailable
        } catch {
            throw APIError.notSignedIn
        }
    }

    private func perform(
        method: String, url: URL, token: String, body: Data?
    ) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        Self.applyCommonHeaders(&request)
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            return (data, http.statusCode)
        } catch let error as URLError {
            throw APIError.isOffline(error) ? APIError.offline : APIError.unavailable
        }
    }

    static func applyCommonHeaders(_ request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
    }
}

/// `POST /auth/refresh` (no bearer token).
nonisolated struct URLSessionRefreshTransport: RefreshTransport {
    var session: URLSession = .shared

    func refresh(baseURL: URL, refreshToken: String) async throws -> RefreshedTokens {
        var request = URLRequest(url: baseURL.appending(path: "auth/refresh"))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        APIClient.applyCommonHeaders(&request)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["refreshToken": refreshToken])

        let data: Data
        let status: Int
        do {
            let (body, response) = try await session.data(for: request)
            data = body
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            throw RefreshTransportError.transient
        }

        if (200..<300).contains(status),
           let envelope = try? APICoding.decoder().decode(APIEnvelope<RefreshedTokens>.self, from: data),
           let tokens = envelope.data {
            return tokens
        }
        if status == 401,
           let body = APIErrorBody.decode(data),
           TokenRefresher.revocationMessages.contains(body.message) {
            throw RefreshTransportError.revoked
        }
        throw RefreshTransportError.transient
    }
}
