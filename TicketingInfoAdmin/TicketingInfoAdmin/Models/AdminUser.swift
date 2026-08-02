import Foundation

// MARK: - Admin User

public struct AdminUser: Codable, Identifiable, Equatable {
    public let id: String
    public let email: String
    public let name: String
    public let role: AdminRole
    public let avatarURL: String?
    public let lastLogin: Date
    public let isTwoFactorEnabled: Bool

    /// `isTwoFactorEnabled` no longer defaults to `true`.
    ///
    /// The audited model asserted 2FA was enabled while nothing in the codebase
    /// implemented it — a false security claim to the operator the moment it
    /// rendered anywhere. It must now be supplied explicitly, and the only honest
    /// source is the server. (Audit M-13.)
    public init(
        id: String = UUID().uuidString,
        email: String,
        name: String,
        role: AdminRole,
        avatarURL: String? = nil,
        lastLogin: Date = Date(),
        isTwoFactorEnabled: Bool
    ) {
        self.id = id
        self.email = email
        self.name = name
        self.role = role
        self.avatarURL = avatarURL
        self.lastLogin = lastLogin
        self.isTwoFactorEnabled = isTwoFactorEnabled
    }
}

/// Roles, ordered least to most privileged.
///
/// Note these are display names only. The audited code hardcoded `.superAdmin`
/// on every login; authorization decisions must come from server-issued claims,
/// never from a value the client assigns to itself.
public enum AdminRole: String, Codable, CaseIterable {
    case analyst = "Analytics Viewer"
    case agent = "Travel Consultant"
    case travelDeskManager = "Travel Desk Manager"
    case superAdmin = "Super Admin"
}

// MARK: - Auth transport

/// Shape of the login/refresh response.
///
/// Field names follow a conventional OAuth2 password flow and **must** be
/// verified against the real API documentation before use. (Audit §12.)
public struct AuthTokenResponse: Codable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresIn: Int
    public let tokenType: String
    public let user: AdminUser

    public func toSession() -> AuthSession {
        AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(expiresIn)),
            user: user
        )
    }
}

public struct LoginPayload: Encodable {
    public let password: String
    public let deviceIdentifier: String

    public init(password: String, deviceIdentifier: String = DeviceIdentity.current) {
        self.password = password
        self.deviceIdentifier = deviceIdentifier
    }
}

/// Stable per-install identifier, so the server can bind sessions to a device and
/// support the multi-device revocation the audit found missing.
public enum DeviceIdentity {
    private static let key = "org.ticketing-info.admin.device-identifier"

    public static var current: String {
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }
        let generated = UUID().uuidString
        UserDefaults.standard.set(generated, forKey: key)
        return generated
    }
}

// MARK: - Dashboard metrics

/// Operational metrics.
///
/// **Every default value has been removed.** The audited version supplied
/// defaults for all fourteen fields — `todayVisitors: 3482`,
/// `totalRevenue: 42850.00`, `serverUptimePercentage: 99.98` and so on — which
/// meant a real API response with missing or malformed fields would silently
/// decode into plausible invented figures rather than failing. Absent data must
/// now surface as a decode error the UI can report. (Audit C-4.)
public struct DashboardMetrics: Codable, Equatable {
    public let websiteStatus: HealthStatus
    public let todayVisitors: Int
    public let currentLiveVisitors: Int
    public let leadsCount: Int
    public let phoneCallsCount: Int
    public let emailClicksCount: Int
    public let bookingsCount: Int
    public let totalRevenue: Decimal
    public let currencyCode: String
    public let pendingRequests: Int
    public let recentMessagesCount: Int
    public let serverCPUUsage: Double
    public let serverMemoryUsage: Double
    public let serverUptimePercentage: Double
    public let lastUpdated: Date

    public init(
        websiteStatus: HealthStatus,
        todayVisitors: Int,
        currentLiveVisitors: Int,
        leadsCount: Int,
        phoneCallsCount: Int,
        emailClicksCount: Int,
        bookingsCount: Int,
        totalRevenue: Decimal,
        currencyCode: String,
        pendingRequests: Int,
        recentMessagesCount: Int,
        serverCPUUsage: Double,
        serverMemoryUsage: Double,
        serverUptimePercentage: Double,
        lastUpdated: Date
    ) {
        self.websiteStatus = websiteStatus
        self.todayVisitors = todayVisitors
        self.currentLiveVisitors = currentLiveVisitors
        self.leadsCount = leadsCount
        self.phoneCallsCount = phoneCallsCount
        self.emailClicksCount = emailClicksCount
        self.bookingsCount = bookingsCount
        self.totalRevenue = totalRevenue
        self.currencyCode = currencyCode
        self.pendingRequests = pendingRequests
        self.recentMessagesCount = recentMessagesCount
        self.serverCPUUsage = serverCPUUsage
        self.serverMemoryUsage = serverMemoryUsage
        self.serverUptimePercentage = serverUptimePercentage
        self.lastUpdated = lastUpdated
    }
}

public enum HealthStatus: String, Codable, CaseIterable {
    case operational = "Operational"
    case degraded = "Degraded Performance"
    case offline = "System Offline"
    case maintenance = "Scheduled Maintenance"

    /// SF Symbol so status is not conveyed by colour alone — WCAG 1.4.1.
    /// The audited UI used green/orange/red badges with no other differentiator.
    /// (Audit §9.)
    public var symbolName: String {
        switch self {
        case .operational: return "checkmark.circle.fill"
        case .degraded: return "exclamationmark.triangle.fill"
        case .offline: return "xmark.octagon.fill"
        case .maintenance: return "wrench.and.screwdriver.fill"
        }
    }

    public var isHealthy: Bool { self == .operational }
}
