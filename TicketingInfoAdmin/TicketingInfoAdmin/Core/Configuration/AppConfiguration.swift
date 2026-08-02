import Foundation

/// Central configuration. Previously these values were scattered as string
/// literals across `APIService`, `SecureWebView`, `GenericModuleView` and the
/// views themselves, which made it impossible to audit what the app talks to.
///
/// Nothing here is a secret. Do not add API keys, tokens, or credentials to this
/// file — it is compiled into the binary and trivially recoverable from an IPA.
public enum AppConfiguration {

    // MARK: - Endpoints

    /// Canonical origin for both API traffic and embedded admin web modules.
    public static let baseURL = URL(string: "https://www.ticketing-info.org")!

    /// Root path for the JSON admin API.
    ///
    /// - Important: Placeholder. The real value must come from the backend API
    ///   documentation. `AppConfiguration.isBackendConfigured` returns false
    ///   until `apiPathPrefix` is confirmed against the live service, and the
    ///   app refuses to authenticate in Release builds while that is the case.
    ///   See `AUDIT_REPORT.md` §12.
    public static let apiPathPrefix = "/api/admin/v1"

    // MARK: - Admin panel (web)

    /// The web admin console, which is what this app actually presents.
    ///
    /// The native screens in `Views/Dashboard` and `Views/Modules` are retained
    /// but unreachable: they depend on a JSON admin API that does not exist. The
    /// real backend exposes a **cookie-session** admin panel — `POST
    /// /api/admin/login` takes a single shared password and sets an httpOnly
    /// `admin_session` cookie, with no bearer token, no refresh token and no user
    /// object. That is incompatible with `AuthenticationService`'s OAuth2-shaped
    /// model, so authentication is delegated to the panel itself, where it
    /// genuinely happens against the live server.
    ///
    /// Requesting `/admin` unauthenticated redirects to `/admin/login`, so this
    /// single entry point covers both the signed-in and signed-out cases.
    public static let adminPanelPath = "/admin"

    /// Sign-out. A GET that clears the `admin_session` cookie and redirects to
    /// the login page.
    ///
    /// - Warning: This expires the *cookie*, not the *session*. The backend
    ///   derives the token as `SHA-256("ticketing-info-admin:" + ADMIN_PASSWORD)`
    ///   with no nonce, issue time, or server-side record, so the same value is
    ///   valid forever and is accepted again if replayed. It is password-
    ///   equivalent. Signing out does not revoke it, and it only stops being
    ///   valid when `ADMIN_PASSWORD` itself is changed. Treat a captured cookie
    ///   as a compromised password.
    public static let adminLogoutPath = "/admin/logout"

    public static var adminPanelURL: URL {
        baseURL.appendingPathComponent(adminPanelPath)
    }

    public static var adminLogoutURL: URL {
        baseURL.appendingPathComponent(adminLogoutPath)
    }

    /// Hosts the embedded `WKWebView` is permitted to navigate to.
    ///
    /// Anything not on this list is handed to Safari, where the user can see a
    /// real URL bar. Prevents an arbitrary origin rendering inside a chrome the
    /// operator trusts as their admin console. (Audit C-7.)
    public static let allowedWebViewHosts: Set<String> = [
        "www.ticketing-info.org",
        "ticketing-info.org"
    ]

    // MARK: - Transport security

    /// Base64-encoded SHA-256 hashes of the *SubjectPublicKeyInfo* of certificates
    /// permitted for `baseURL`.
    ///
    /// Pinning is enforced only when this set is non-empty, so the app remains
    /// usable before pins are supplied. Populate with at least two values — the
    /// current leaf/intermediate and a backup — or certificate rotation will
    /// hard-fail every client in the field with no remote recovery path.
    ///
    /// Generate with:
    /// ```
    /// openssl s_client -servername www.ticketing-info.org \
    ///   -connect www.ticketing-info.org:443 </dev/null 2>/dev/null \
    ///   | openssl x509 -pubkey -noout \
    ///   | openssl pkey -pubin -outform der \
    ///   | openssl dgst -sha256 -binary | base64
    /// ```
    ///
    /// - Note: The previous implementation carried a `// MARK: - SSL Pinning`
    ///   comment above a plain `SecTrustEvaluateWithError` call, which performs
    ///   only default system trust evaluation. That is not pinning, and the
    ///   comment caused the control to read as implemented. (Audit C-5.)
    public static let pinnedPublicKeyHashes: Set<String> = [
        // e.g. "YLh1dUR9y6Kja30RrAn7JKnbQG/uEtLMkBgFF2Fuihg="
    ]

    public static var isCertificatePinningEnabled: Bool {
        !pinnedPublicKeyHashes.isEmpty
    }

    // MARK: - Backend readiness

    /// Whether the app has a confirmed backend to authenticate against.
    ///
    /// Until the API contract is supplied, Release builds must not pretend to
    /// authenticate. `AuthenticationService` consults this before permitting any
    /// login. (Audit C-1.)
    public static var isBackendConfigured: Bool {
        // Flip to `true` only once `apiPathPrefix` and the auth endpoints below
        // are verified against the live service.
        false
    }

    // MARK: - Auth endpoints
    //
    // Paths are relative to `apiPathPrefix`. Names reflect a conventional
    // OAuth2-style password/refresh flow; correct them against the real API
    // documentation before enabling `isBackendConfigured`.

    public enum AuthEndpoint {
        public static let login = "/auth/login"
        public static let refresh = "/auth/refresh"
        public static let logout = "/auth/logout"
        public static let revokeAll = "/auth/logout-all"
        public static let registerPushToken = "/devices/register"
    }

    // MARK: - Session policy

    /// How long before expiry a token is proactively refreshed.
    public static let tokenRefreshLeeway: TimeInterval = 120

    /// Idle period after which the session is dropped and the operator must
    /// re-authenticate. Admin consoles left open on an unlocked desk are a
    /// standard exposure; there was previously no expiry of any kind.
    public static let idleSessionTimeout: TimeInterval = 30 * 60

    // MARK: - Networking policy

    public static let requestTimeout: TimeInterval = 15
    public static let resourceTimeout: TimeInterval = 30
    public static let maxRetryAttempts = 3

    // MARK: - Contact details
    //
    // Previously hardcoded inside view bodies. Still not localised — see
    // AUDIT_REPORT.md L-6 — but at least now they exist in one place.

    public static let deskPhoneNumber = "+17077815595"
    public static let deskPhoneDisplay = "+1 (707) 781-5595"
    public static let companyAddress = "Ticketing-Info LLC • Sheridan, WY 82801 USA"
}
