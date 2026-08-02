import Foundation
import os

// MARK: - Errors

public enum APIError: LocalizedError, Equatable {
    case backendNotConfigured
    case invalidURL
    case offline
    case timedOut
    case transportSecurityFailure
    case networkFailure(String)
    case unauthorized
    case forbidden
    case notFound
    case rateLimited(retryAfter: TimeInterval?)
    case serverError(status: Int, message: String?)
    case decodingError(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .backendNotConfigured:
            return "No backend is configured for this build. See AUDIT_REPORT.md §12."
        case .invalidURL:
            return "The endpoint URL is invalid."
        case .offline:
            return "No internet connection. Check your network and try again."
        case .timedOut:
            return "The request timed out. The server may be busy."
        case .transportSecurityFailure:
            return "Secure connection could not be verified. This may indicate an insecure network."
        case .networkFailure(let detail):
            return "Network connection failed: \(detail)"
        case .unauthorized:
            return "Your session has expired. Please sign in again."
        case .forbidden:
            return "You do not have permission to perform this action."
        case .notFound:
            return "The requested resource was not found."
        case .rateLimited(let retryAfter):
            if let seconds = retryAfter {
                return "Too many requests. Try again in \(Int(seconds)) seconds."
            }
            return "Too many requests. Please slow down and try again shortly."
        case .serverError(let status, let message):
            return message.map { "Server error (\(status)): \($0)" }
                ?? "The server encountered an error (\(status))."
        case .decodingError(let detail):
            return "Unexpected data from server: \(detail)"
        case .cancelled:
            return "The request was cancelled."
        }
    }

    /// Whether retrying unchanged could plausibly succeed. Drives the retry loop
    /// and whether the UI offers a Retry button.
    public var isRetryable: Bool {
        switch self {
        case .offline, .timedOut, .rateLimited, .networkFailure:
            return true
        case .serverError(let status, _):
            return status >= 500
        default:
            return false
        }
    }
}

// MARK: - Protocol

/// Injectable seam. The audited code reached `APIService.shared` directly, which
/// made every consumer untestable without live network access. (Audit M-12.)
public protocol APIClient: Sendable {
    func send<T: Decodable>(_ request: APIRequest, as type: T.Type) async throws -> T
    func send(_ request: APIRequest) async throws
}

// MARK: - Request

public struct APIRequest: Sendable {
    public enum Method: String, Sendable {
        case get = "GET"
        case post = "POST"
        case put = "PUT"
        case patch = "PATCH"
        case delete = "DELETE"
    }

    public var path: String
    public var method: Method
    public var queryItems: [URLQueryItem]
    public var body: Data?
    public var requiresAuthentication: Bool
    public var additionalHeaders: [String: String]

    public init(
        path: String,
        method: Method = .get,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil,
        requiresAuthentication: Bool = true,
        additionalHeaders: [String: String] = [:]
    ) {
        self.path = path
        self.method = method
        self.queryItems = queryItems
        self.body = body
        self.requiresAuthentication = requiresAuthentication
        self.additionalHeaders = additionalHeaders
    }

    /// Convenience for JSON bodies.
    public static func json<B: Encodable>(
        path: String,
        method: Method,
        body: B,
        requiresAuthentication: Bool = true
    ) throws -> APIRequest {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return APIRequest(
            path: path,
            method: method,
            body: try encoder.encode(body),
            requiresAuthentication: requiresAuthentication,
            additionalHeaders: ["Content-Type": "application/json"]
        )
    }
}

/// Envelope for paginated collections. Field names are a placeholder pending the
/// real API documentation — see AUDIT_REPORT.md §12.
public struct Paginated<Item: Decodable>: Decodable {
    public let items: [Item]
    public let page: Int
    public let pageSize: Int
    public let totalCount: Int

    public var hasMore: Bool { page * pageSize < totalCount }
}

// MARK: - Service

/// - Note: `@unchecked Sendable` is deliberate. `session` must be a `var` because
///   `URLSession(configuration:delegate:delegateQueue:)` needs `self` as its
///   delegate, which is unavailable until after `super.init()`. It is assigned
///   exactly once during initialisation and never mutated afterwards, so the
///   conformance is sound even though the compiler cannot prove it.
public final class APIService: NSObject, APIClient, URLSessionDelegate, @unchecked Sendable {

    public static let shared = APIService()

    private var session: URLSession!
    private let pinner: CertificatePinner
    private let tokenProvider: @Sendable () async -> String?
    private let onUnauthorized: @Sendable () async -> Void

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "APIService"
    )

    /// - Parameters:
    ///   - tokenProvider: Supplies a valid access token, refreshing if needed.
    ///     Injected rather than reaching into the Keychain directly, so the
    ///     networking layer holds no credential policy.
    ///   - onUnauthorized: Invoked on a 401 that survives one refresh attempt.
    public init(
        pinner: CertificatePinner = CertificatePinner(),
        tokenProvider: @escaping @Sendable () async -> String? = { nil },
        onUnauthorized: @escaping @Sendable () async -> Void = {}
    ) {
        self.pinner = pinner
        self.tokenProvider = tokenProvider
        self.onUnauthorized = onUnauthorized
        super.init()

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = AppConfiguration.requestTimeout
        configuration.timeoutIntervalForResource = AppConfiguration.resourceTimeout
        configuration.requestCachePolicy = .reloadRevalidatingCacheData
        configuration.waitsForConnectivity = false
        configuration.httpAdditionalHeaders = [
            "Accept": "application/json",
            "User-Agent": Self.userAgent
        ]
        // Credentials must never land in the shared URL cache.
        configuration.urlCache = nil

        self.session = URLSession(configuration: configuration,
                                  delegate: self,
                                  delegateQueue: nil)
    }

    private static var userAgent: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "TicketingInfoAdmin/\(version) (\(build)); iOS"
    }

    // MARK: - Sending

    public func send<T: Decodable>(_ request: APIRequest, as type: T.Type) async throws -> T {
        let data = try await perform(request)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        do {
            return try decoder.decode(T.self, from: data)
        } catch let error as DecodingError {
            // Log the shape problem, never the payload — responses carry customer PII.
            Self.logger.error("Decoding failed for \(String(describing: T.self), privacy: .public)")
            throw APIError.decodingError(Self.describe(error))
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    public func send(_ request: APIRequest) async throws {
        _ = try await perform(request)
    }

    // MARK: - Core request path with retry

    private func perform(_ request: APIRequest) async throws -> Data {
        guard AppConfiguration.isBackendConfigured else {
            throw APIError.backendNotConfigured
        }

        var lastError: APIError = .networkFailure("unknown")

        for attempt in 0..<AppConfiguration.maxRetryAttempts {
            if attempt > 0 {
                // Exponential backoff with jitter, so a recovering server is not
                // stampeded by every client retrying on the same schedule.
                let backoff = pow(2.0, Double(attempt - 1))
                let jitter = Double.random(in: 0...0.3)
                try? await Task.sleep(nanoseconds: UInt64((backoff + jitter) * 1_000_000_000))
            }

            do {
                return try await executeOnce(request)
            } catch let error as APIError {
                lastError = error

                if error == .unauthorized {
                    await onUnauthorized()
                    throw error
                }
                guard error.isRetryable else { throw error }

                Self.logger.warning(
                    "Attempt \(attempt + 1)/\(AppConfiguration.maxRetryAttempts) failed, retrying"
                )
            } catch is CancellationError {
                throw APIError.cancelled
            }
        }

        throw lastError
    }

    private func executeOnce(_ request: APIRequest) async throws -> Data {
        let urlRequest = try await buildURLRequest(from: request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch let error as URLError {
            throw Self.mapURLError(error)
        } catch {
            throw APIError.networkFailure(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.networkFailure("Malformed server response.")
        }

        switch http.statusCode {
        case 200...299:
            return data
        case 401:
            throw APIError.unauthorized
        case 403:
            throw APIError.forbidden
        case 404:
            throw APIError.notFound
        case 429:
            let retryAfter = (http.value(forHTTPHeaderField: "Retry-After")).flatMap(TimeInterval.init)
            throw APIError.rateLimited(retryAfter: retryAfter)
        default:
            throw APIError.serverError(status: http.statusCode,
                                       message: Self.errorMessage(from: data))
        }
    }

    private func buildURLRequest(from request: APIRequest) async throws -> URLRequest {
        var components = URLComponents(
            url: AppConfiguration.baseURL
                .appendingPathComponent(AppConfiguration.apiPathPrefix)
                .appendingPathComponent(request.path),
            resolvingAgainstBaseURL: false
        )
        if !request.queryItems.isEmpty {
            components?.queryItems = request.queryItems
        }

        guard let url = components?.url else { throw APIError.invalidURL }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.httpBody = request.body

        for (field, value) in request.additionalHeaders {
            urlRequest.setValue(value, forHTTPHeaderField: field)
        }

        if request.requiresAuthentication {
            guard let token = await tokenProvider() else {
                throw APIError.unauthorized
            }
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        return urlRequest
    }

    // MARK: - Transport security

    public func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let host = challenge.protectionSpace.host

        switch pinner.evaluate(serverTrust: serverTrust, host: host) {
        case .matched, .notEnforced:
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        case .rejectedUntrustedChain:
            Self.logger.error("TLS chain validation failed for \(host, privacy: .public)")
            completionHandler(.cancelAuthenticationChallenge, nil)
        case .rejectedNoPinMatch:
            Self.logger.error("Certificate pin mismatch for \(host, privacy: .public)")
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    // MARK: - Helpers

    private static func mapURLError(_ error: URLError) -> APIError {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return .offline
        case .timedOut:
            return .timedOut
        case .cancelled:
            return .cancelled
        case .serverCertificateUntrusted,
             .serverCertificateHasBadDate,
             .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid,
             .secureConnectionFailed,
             .clientCertificateRejected:
            return .transportSecurityFailure
        default:
            return .networkFailure(error.localizedDescription)
        }
    }

    private static func errorMessage(from data: Data) -> String? {
        struct ServerError: Decodable {
            let message: String?
            let error: String?
        }
        guard let decoded = try? JSONDecoder().decode(ServerError.self, from: data) else {
            return nil
        }
        return decoded.message ?? decoded.error
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, _):
            return "missing field '\(key.stringValue)'"
        case .typeMismatch(let type, let context):
            return "expected \(type) at \(context.codingPath.map(\.stringValue).joined(separator: "."))"
        case .valueNotFound(let type, let context):
            return "null \(type) at \(context.codingPath.map(\.stringValue).joined(separator: "."))"
        case .dataCorrupted(let context):
            return context.debugDescription
        @unknown default:
            return "unrecognised decoding failure"
        }
    }
}
