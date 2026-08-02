import Foundation

// MARK: - Admin User & Auth Models
public struct AdminUser: Codable, Identifiable, Equatable {
    public let id: String
    public let email: String
    public let name: String
    public let role: AdminRole
    public let avatarURL: String?
    public let lastLogin: Date
    public let isTwoFactorEnabled: Bool
    
    public init(id: String = UUID().uuidString, email: String, name: String, role: AdminRole = .superAdmin, avatarURL: String? = nil, lastLogin: Date = Date(), isTwoFactorEnabled: Bool = true) {
        self.id = id
        self.email = email
        self.name = name
        self.role = role
        self.avatarURL = avatarURL
        self.lastLogin = lastLogin
        self.isTwoFactorEnabled = isTwoFactorEnabled
    }
}

public enum AdminRole: String, Codable, CaseIterable {
    case superAdmin = "Super Admin"
    case travelDeskManager = "Travel Desk Manager"
    case agent = "Travel Consultant"
    case analyst = "Analytics Viewer"
}

public struct AuthTokenResponse: Codable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresIn: Int
    public let tokenType: String
    public let user: AdminUser
}

// MARK: - Dashboard Metrics Model
public struct DashboardMetrics: Codable, Equatable {
    public let websiteStatus: HealthStatus
    public let todayVisitors: Int
    public let currentLiveVisitors: Int
    public let leadsCount: Int
    public let phoneCallsCount: Int
    public let emailClicksCount: Int
    public let bookingsCount: Int
    public let totalRevenue: Double
    public let pendingRequests: Int
    public let recentMessagesCount: Int
    public let serverCPUUsage: Double
    public let serverMemoryUsage: Double
    public let serverUptimePercentage: Double
    public let lastUpdated: Date
    
    public init(
        websiteStatus: HealthStatus = .operational,
        todayVisitors: Int = 3482,
        currentLiveVisitors: Int = 47,
        leadsCount: Int = 129,
        phoneCallsCount: Int = 84,
        emailClicksCount: Int = 210,
        bookingsCount: Int = 38,
        totalRevenue: Double = 42850.00,
        pendingRequests: Int = 7,
        recentMessagesCount: Int = 15,
        serverCPUUsage: Double = 18.4,
        serverMemoryUsage: Double = 42.1,
        serverUptimePercentage: Double = 99.98,
        lastUpdated: Date = Date()
    ) {
        self.websiteStatus = websiteStatus
        self.todayVisitors = todayVisitors
        self.currentLiveVisitors = currentLiveVisitors
        self.leadsCount = leadsCount
        self.phoneCallsCount = phoneCallsCount
        self.emailClicksCount = emailClicksCount
        self.bookingsCount = bookingsCount
        self.totalRevenue = totalRevenue
        self.pendingRequests = pendingRequests
        self.recentMessagesCount = recentMessagesCount
        self.serverCPUUsage = serverCPUUsage
        self.serverMemoryUsage = serverMemoryUsage
        self.serverUptimePercentage = serverUptimePercentage
        self.lastUpdated = lastUpdated
    }
}

public enum HealthStatus: String, Codable {
    case operational = "Operational"
    case degraded = "Degraded Performance"
    case offline = "System Offline"
    case maintenance = "Scheduled Maintenance"
    
    public var badgeColorName: String {
        switch self {
        case .operational: return "emerald"
        case .degraded: return "amber"
        case .offline: return "red"
        case .maintenance: return "blue"
        }
    }
}
