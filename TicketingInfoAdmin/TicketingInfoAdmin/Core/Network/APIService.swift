import Foundation

public enum APIError: LocalizedError {
    case invalidURL
    case networkFailure(Error)
    case invalidResponse(Int)
    case decodingError(Error)
    case unauthorized
    case serverError(String)
    
    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "The endpoint URL is invalid."
        case .networkFailure(let err): return "Network connection failed: \(err.localizedDescription)"
        case .invalidResponse(let status): return "Server responded with HTTP code \(status)."
        case .decodingError(let err): return "Failed to decode server data: \(err.localizedDescription)"
        case .unauthorized: return "Unauthorized access. Session expired."
        case .serverError(let msg): return "Server Error: \(msg)"
        }
    }
}

public final class APIService: NSObject, URLSessionDelegate {
    public static let shared = APIService()
    private let baseURL = "https://www.ticketing-info.org"
    private var session: URLSession!
    
    private override init() {
        super.init()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.requestCachePolicy = .reloadRevalidatingCacheData
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }
    
    public func fetch<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: "\(baseURL)\(path)") else {
            throw APIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let token = KeychainManager.shared.readString(key: "admin_auth_token") {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw APIError.invalidResponse(-1)
            }
            
            if httpResponse.statusCode == 401 {
                throw APIError.unauthorized
            }
            
            guard (200...299).contains(httpResponse.statusCode) else {
                throw APIError.invalidResponse(httpResponse.statusCode)
            }
            
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: data)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.networkFailure(error)
        }
    }
    
    // MARK: - SSL Pinning Certificate Validation
    public func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        
        var error: CFError?
        let isTrusted = SecTrustEvaluateWithError(serverTrust, &error)
        
        if isTrusted {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
}
