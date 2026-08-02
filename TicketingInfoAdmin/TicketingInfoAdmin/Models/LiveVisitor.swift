import Foundation

// MARK: - Live Visitor Telemetry Model
public struct LiveVisitor: Codable, Identifiable, Equatable {
    public let id: String
    public let ipAddress: String
    public let country: String
    public let countryCode: String
    public let state: String
    public let city: String
    public let device: String
    public let os: String
    public let browser: String
    public let referralSource: String
    public let currentPage: String
    public let entryPage: String
    public let exitPage: String?
    public let timeOnPageSeconds: Int
    public let totalSessionDurationSeconds: Int
    public let scrollDepthPercentage: Int
    public let activeAction: VisitorAction?
    public let timestamp: Date
    
    public init(
        id: String = UUID().uuidString,
        ipAddress: String,
        country: String,
        countryCode: String,
        state: String,
        city: String,
        device: String,
        os: String,
        browser: String,
        referralSource: String,
        currentPage: String,
        entryPage: String,
        exitPage: String? = nil,
        timeOnPageSeconds: Int,
        totalSessionDurationSeconds: Int,
        scrollDepthPercentage: Int = 85,
        activeAction: VisitorAction? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.ipAddress = ipAddress
        self.country = country
        self.countryCode = countryCode
        self.state = state
        self.city = city
        self.device = device
        self.os = os
        self.browser = browser
        self.referralSource = referralSource
        self.currentPage = currentPage
        self.entryPage = entryPage
        self.exitPage = exitPage
        self.timeOnPageSeconds = timeOnPageSeconds
        self.totalSessionDurationSeconds = totalSessionDurationSeconds
        self.scrollDepthPercentage = scrollDepthPercentage
        self.activeAction = activeAction
        self.timestamp = timestamp
    }
}

public enum VisitorAction: String, Codable {
    case callButtonClicked = "Clicked Call Desk"
    case whatsappClicked = "Clicked WhatsApp Chat"
    case quoteSubmitted = "Submitted Quote Form"
    case flightSearched = "Searched Flights"
    case hotelSearched = "Searched Hotels"
    case cruiseInquiry = "Inquired Cruise"
    case visaCheckerUsed = "Used Visa Checker"
}
