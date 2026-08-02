import Foundation

// MARK: - Live visitor telemetry

public struct LiveVisitor: Codable, Identifiable, Equatable {
    public let id: String
    public let ipAddress: String
    public let country: String
    public let countryCode: String
    public let state: String
    public let city: String
    public let device: String
    public let deviceCategory: DeviceCategory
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
        deviceCategory: DeviceCategory,
        os: String,
        browser: String,
        referralSource: String,
        currentPage: String,
        entryPage: String,
        exitPage: String? = nil,
        timeOnPageSeconds: Int,
        totalSessionDurationSeconds: Int,
        scrollDepthPercentage: Int,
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
        self.deviceCategory = deviceCategory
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

    /// Regional indicator flag, or nil when the code cannot produce one.
    ///
    /// The audited view built this inline with a force-unwrapped
    /// `UnicodeScalar(base + v.value)!`. A lowercase, numeric, or three-letter
    /// country code from a real API produces a scalar outside the valid range and
    /// **crashes the app**. It was safe only because the inputs were hardcoded.
    /// (Audit M-9.)
    public var flagEmoji: String? {
        let normalized = countryCode.uppercased()

        guard normalized.count == 2,
              normalized.allSatisfy({ $0.isASCII && $0.isLetter })
        else { return nil }

        let regionalIndicatorBase: UInt32 = 127_397
        var result = ""

        for scalar in normalized.unicodeScalars {
            guard let indicator = UnicodeScalar(regionalIndicatorBase + scalar.value) else {
                return nil
            }
            result.unicodeScalars.append(indicator)
        }

        return result.isEmpty ? nil : result
    }

    /// Location for display, omitting an empty state rather than rendering
    /// "London, " with a trailing comma as the audited view did.
    public var displayLocation: String {
        state.isEmpty ? city : "\(city), \(state)"
    }
}

/// Server-supplied device class.
///
/// Replaces the audited client-side filter, which inferred category by substring
/// matching on a free-text device name — `device.contains("Mac")` for desktop,
/// `contains("iPhone") || contains("Android") || contains("Pixel")` for mobile.
/// A Windows desktop, an iPad, or any unrecognised device fell through every
/// filter and became invisible in the list.
public enum DeviceCategory: String, Codable, CaseIterable {
    case desktop = "Desktop"
    case mobile = "Mobile"
    case tablet = "Tablet"
    case other = "Other"

    public var symbolName: String {
        switch self {
        case .desktop: return "desktopcomputer"
        case .mobile: return "iphone"
        case .tablet: return "ipad"
        case .other: return "questionmark.circle"
        }
    }
}

public enum VisitorAction: String, Codable, CaseIterable {
    case callButtonClicked = "Clicked Call Desk"
    case whatsappClicked = "Clicked WhatsApp Chat"
    case quoteSubmitted = "Submitted Quote Form"
    case flightSearched = "Searched Flights"
    case hotelSearched = "Searched Hotels"
    case cruiseInquiry = "Inquired Cruise"
    case visaCheckerUsed = "Used Visa Checker"

    public var symbolName: String {
        switch self {
        case .callButtonClicked: return "phone.fill"
        case .whatsappClicked: return "message.fill"
        case .quoteSubmitted: return "doc.text.fill"
        case .flightSearched: return "airplane"
        case .hotelSearched: return "bed.double.fill"
        case .cruiseInquiry: return "ferry.fill"
        case .visaCheckerUsed: return "checkmark.shield.fill"
        }
    }
}
