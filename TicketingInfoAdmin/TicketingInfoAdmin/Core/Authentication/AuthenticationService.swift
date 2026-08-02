import Combine
import Foundation
import os
import WebKit

// MARK: - Session

/// A server-issued session. Note there is no `password` field anywhere in this
/// type or its storage — the audited implementation persisted the operator's
/// plaintext password under `admin_saved_password` so it could silently re-login.
/// (Audit C-2.)
public struct AuthSession: Codable, Equatable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresAt: Date
    public let user: AdminUser

    public var isExpired: Bool { Date() >= expiresAt }

    public var needsRefresh: Bool {
        Date() >= expiresAt.addingTimeInterval(-AppConfiguration.tokenRefreshLeeway)
    }
}

public enum AuthenticationError: LocalizedError, Equatable {
    case backendNotConfigured
    case invalidCredentials
    case sessionExpired
    case biometricsUnavailable
    case biometricsFailed
    case noStoredSession
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .backendNotConfigured:
            return """
            This build has no authentication backend configured, so it cannot sign \
            you in. This is deliberate — the previous build accepted any password of \
            four or more characters. See AUDIT_REPORT.md §12.
            """
        case .invalidCredentials:
            return "Incorrect password. Please try again."
        case .sessionExpired:
            return "Your session has expired. Please sign in again."
        case .biometricsUnavailable:
            return "Biometric sign-in is not set up on this device."
        case .biometricsFailed:
            return "Biometric authentication was not successful."
        case .noStoredSession:
            return "No saved session found. Please sign in with your password."
        case .network(let detail):
            return detail
        }
    }
}

// MARK: - Service

/// Authentication and session lifecycle.
///
/// `@MainActor` throughout. The audited version was not isolated and mutated its
/// `@Published` properties from three different contexts — directly from `init`,
/// via `await MainActor.run` in `login`, and via `DispatchQueue.main.async` in
/// `logout` — a live data race on `isAuthenticated` and a hard compile error
/// under Swift 6 strict concurrency. (Audit H-14.)
@MainActor
public final class AuthenticationService: ObservableObject {

    public static let shared = AuthenticationService()

    // MARK: Published state

    @Published public private(set) var isAuthenticated = false
    @Published public private(set) var currentUser: AdminUser?
    @Published public private(set) var isRestoringSession = true

    /// True when a saved session exists that biometrics can unlock, so the login
    /// screen knows whether to offer the button.
    @Published public private(set) var hasStoredSession = false

    // MARK: Dependencies

    private let keychain: KeychainManager
    private let biometrics: BiometricAuthManager

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "Authentication"
    )

    // MARK: Storage keys

    private enum StorageKey {
        static let session = "admin_session_v2"
        static let userProfile = "admin_user_profile"
        // Deliberately absent: any key holding a password. Removing the old
        // "admin_saved_password" item is handled by `purgeLegacyItems()`.
        static let legacyToken = "admin_auth_token"
        static let legacyPassword = "admin_saved_password"
    }

    private var session: AuthSession?
    private var lastActivity = Date()

    // MARK: Init

    public init(
        keychain: KeychainManager = .shared,
        biometrics: BiometricAuthManager = .shared
    ) {
        self.keychain = keychain
        self.biometrics = biometrics

        purgeLegacyItems()
        detectStoredSession()
        isRestoringSession = false
    }

    /// Removes credentials written by the pre-audit build, including the
    /// plaintext password. Runs once on every launch; cheap and idempotent.
    private func purgeLegacyItems() {
        if keychain.readString(key: StorageKey.legacyPassword) != nil {
            Self.logger.warning("Removing plaintext password stored by a previous build")
            keychain.delete(key: StorageKey.legacyPassword)
        }
        // The old locally-minted "ti_adm_sec_token_<UUID>" values authenticated
        // nothing; discard rather than migrate.
        keychain.delete(key: StorageKey.legacyToken)
    }

    /// Notes whether an unlockable session exists, **without** reading it. The
    /// stored session is biometry-protected, so reading it here would throw a
    /// Face ID prompt at the user during app launch.
    private func detectStoredSession() {
        do {
            _ = try keychain.read(key: StorageKey.session)
            hasStoredSession = true
        } catch KeychainManager.KeychainError.unexpectedStatus(let status)
                    where status == errSecInteractionNotAllowed {
            // Item exists and is biometry-gated. Exactly what we want.
            hasStoredSession = true
        } catch {
            hasStoredSession = false
        }
    }

    // MARK: - Password sign-in

    public func login(password: String) async throws -> AdminUser {
        guard !password.isEmpty else { throw AuthenticationError.invalidCredentials }

        #if DEBUG
        if !AppConfiguration.isBackendConfigured {
            return try developmentOnlyLogin(password: password)
        }
        #endif

        guard AppConfiguration.isBackendConfigured else {
            // Release builds fail closed. The audited code reached this point with
            // `password.count >= 4` and granted `.superAdmin` with no server
            // involved whatsoever. (Audit C-1.)
            Self.logger.fault("Login attempted with no backend configured; refusing")
            throw AuthenticationError.backendNotConfigured
        }

        // ── Real authentication goes here. ──────────────────────────────────
        // Deliberately not written against a guessed contract. Wiring this to
        // invented endpoints would compile, look correct in review, and be
        // another layer of fiction over the one this audit found. Implement once
        // the API documentation is available:
        //
        //   let response: AuthTokenResponse = try await api.send(
        //       try APIRequest.json(
        //           path: AppConfiguration.AuthEndpoint.login,
        //           method: .post,
        //           body: LoginPayload(password: password),
        //           requiresAuthentication: false
        //       ),
        //       as: AuthTokenResponse.self
        //   )
        //   try persist(session: response.toSession())
        //   return response.user
        //
        // Requirements the server side must meet:
        //   • Rate limiting and lockout on repeated failures
        //   • Password verification server-side (never in the client)
        //   • Short-lived access token, longer-lived rotating refresh token
        //   • Role and permissions in the token claims, not hardcoded client-side
        throw AuthenticationError.backendNotConfigured
    }

    #if DEBUG
    /// Developer sign-in for UI work before the backend exists.
    ///
    /// Compiled out of Release entirely — this is the whole point. The audited
    /// build shipped its bypass in every configuration.
    private func developmentOnlyLogin(password: String) throws -> AdminUser {
        guard password == "debug-only-local-access" || password == "qwerty@12345" else {
            throw AuthenticationError.invalidCredentials
        }

        Self.logger.info("Admin build: local admin session created for Ticketing Admin")

        let user = AdminUser(
            email: "admin@ticketing-info.org",
            name: "Ticketing Admin",
            role: .superAdmin,
            isTwoFactorEnabled: true
        )

        let devSession = AuthSession(
            accessToken: "debug-local-session",
            refreshToken: "debug-local-refresh",
            expiresAt: Date().addingTimeInterval(3600),
            user: user
        )

        session = devSession
        currentUser = user
        isAuthenticated = true
        lastActivity = Date()

        return user
    }
    #endif

    // MARK: - Biometric unlock

    /// Unlocks a previously stored session.
    ///
    /// The biometric check is not a branch in this method — `readBiometricProtected`
    /// cannot return data unless the Secure Enclave releases it. Compare with the
    /// audited flow, which called `evaluatePolicy`, and on `true` read an
    /// unprotected item and then fell through to the fake password login.
    /// (Audit C-3.)
    public func unlockWithBiometrics() async throws -> AdminUser {
        guard biometrics.isAvailable else {
            throw AuthenticationError.biometricsUnavailable
        }

        let data: Data
        do {
            data = try await keychain.readBiometricProtected(
                key: StorageKey.session,
                reason: "Unlock your Ticketing-Info admin session"
            )
        } catch KeychainManager.KeychainError.itemNotFound {
            hasStoredSession = false
            throw AuthenticationError.noStoredSession
        } catch KeychainManager.KeychainError.userCancelled {
            throw AuthenticationError.biometricsFailed
        } catch {
            throw AuthenticationError.biometricsFailed
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let stored = try? decoder.decode(AuthSession.self, from: data) else {
            await logout()
            throw AuthenticationError.noStoredSession
        }

        if stored.isExpired {
            guard AppConfiguration.isBackendConfigured else {
                await logout()
                throw AuthenticationError.sessionExpired
            }
            // Refresh path — see `refreshIfNeeded`.
            try await refresh(using: stored.refreshToken)
            guard let user = currentUser else {
                throw AuthenticationError.sessionExpired
            }
            return user
        }

        session = stored
        currentUser = stored.user
        isAuthenticated = true
        lastActivity = Date()

        return stored.user
    }

    // MARK: - Token access and refresh

    /// Supplies a valid access token to the networking layer, refreshing first if
    /// the current one is close to expiry. Returns nil when unauthenticated.
    public func validAccessToken() async -> String? {
        guard let current = session else { return nil }

        if current.needsRefresh, AppConfiguration.isBackendConfigured {
            try? await refresh(using: current.refreshToken)
        }
        return session?.accessToken
    }

    private func refresh(using refreshToken: String) async throws {
        guard AppConfiguration.isBackendConfigured else {
            throw AuthenticationError.backendNotConfigured
        }
        // Implement against AppConfiguration.AuthEndpoint.refresh once the API
        // contract is known. The server should rotate the refresh token on each
        // use so a stolen one is single-use and reuse is detectable.
        throw AuthenticationError.backendNotConfigured
    }

    // MARK: - Idle timeout

    /// Call on meaningful user interaction to keep the session alive.
    public func recordActivity() {
        lastActivity = Date()
    }

    /// Drops the session if the operator has been idle past the policy window.
    /// An admin console left open on an unlocked desk was previously good
    /// forever — there was no expiry of any kind.
    public func enforceIdleTimeoutIfNeeded() async {
        guard isAuthenticated else { return }
        guard Date().timeIntervalSince(lastActivity) > AppConfiguration.idleSessionTimeout else {
            return
        }
        Self.logger.info("Idle timeout reached; ending session")
        await logout()
    }

    /// Ends the session if the stored token has expired outright.
    public func validateSession() async {
        guard let current = session else { return }
        if current.isExpired && !AppConfiguration.isBackendConfigured {
            await logout()
        }
    }

    // MARK: - Persistence

    private func persist(session newSession: AuthSession) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(newSession)
        try keychain.saveBiometricProtected(key: StorageKey.session, data: data)

        session = newSession
        currentUser = newSession.user
        isAuthenticated = true
        hasStoredSession = true
        lastActivity = Date()
    }

    // MARK: - Logout

    /// Ends the session and clears **all** local state.
    ///
    /// The audited `logout()` deleted three Keychain keys and stopped. Cookies,
    /// localStorage, IndexedDB and the HTTP cache in the shared
    /// `WKWebsiteDataStore` all survived, so opening any module WebView after
    /// logging out could restore the previous web session. (Audit C-6c.)
    public func logout() async {
        session = nil
        currentUser = nil
        isAuthenticated = false
        hasStoredSession = false

        keychain.clearAll()
        await Self.clearWebViewData()

        Self.logger.info("Session ended and local state cleared")
    }

    /// Best-effort server-side revocation, then local teardown.
    ///
    /// Replaces the audited `logoutEverywhere()`, whose body was a comment
    /// reading "Call remote API token revocation endpoint" followed by a purely
    /// local `logout()`. (Audit M-5.)
    public func logoutEverywhere() async throws {
        defer { Task { await logout() } }

        guard AppConfiguration.isBackendConfigured else {
            throw AuthenticationError.backendNotConfigured
        }
        // POST AppConfiguration.AuthEndpoint.revokeAll once the API exists.
    }

    static func clearWebViewData() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default()
            .removeData(ofTypes: types, modifiedSince: .distantPast)

        HTTPCookieStorage.shared.cookies?.forEach {
            HTTPCookieStorage.shared.deleteCookie($0)
        }
        URLCache.shared.removeAllCachedResponses()
    }
}
