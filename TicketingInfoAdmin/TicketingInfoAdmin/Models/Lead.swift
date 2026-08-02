import Foundation

// MARK: - Lead

public struct Lead: Codable, Identifiable, Equatable {
    public let id: String
    public let customerName: String
    public let email: String
    public let phone: String
    public let serviceType: ServiceType
    public let destination: String
    public let travelDates: String
    public let paxCount: Int
    public let estimatedBudget: Decimal
    public let currencyCode: String
    public let status: LeadStatus
    public let assignedAgentId: String?
    public let notes: String?
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        customerName: String,
        email: String,
        phone: String,
        serviceType: ServiceType,
        destination: String,
        travelDates: String,
        paxCount: Int,
        estimatedBudget: Decimal,
        currencyCode: String = "USD",
        status: LeadStatus,
        assignedAgentId: String? = nil,
        notes: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.customerName = customerName
        self.email = email
        self.phone = phone
        self.serviceType = serviceType
        self.destination = destination
        self.travelDates = travelDates
        self.paxCount = paxCount
        self.estimatedBudget = estimatedBudget
        self.currencyCode = currencyCode
        self.status = status
        self.assignedAgentId = assignedAgentId
        self.notes = notes
        self.createdAt = createdAt
    }

    /// Digits-only form for `tel:` URLs.
    ///
    /// The audited call button interpolated the display string directly —
    /// `URL(string: "tel:+1 (415) 892-1044")` — which contains spaces and
    /// parentheses and therefore returns nil. The button silently did nothing for
    /// every lead whose number was formatted.
    public var dialableNumber: String? {
        let allowed = CharacterSet(charactersIn: "+0123456789")
        let stripped = phone.unicodeScalars.filter { allowed.contains($0) }
        let result = String(String.UnicodeScalarView(stripped))
        return result.isEmpty ? nil : result
    }
}

public enum ServiceType: String, Codable, CaseIterable {
    case flight = "Flight"
    case hotel = "Hotel"
    case cruise = "Cruise"
    case vacationPackage = "Vacation Package"
    case carRental = "Car Rental"
    case amtrakTrain = "Amtrak Rail"
    case travelInsurance = "Travel Insurance"
    case visaAssistance = "Visa Assistance"

    public var symbolName: String {
        switch self {
        case .flight: return "airplane"
        case .hotel: return "bed.double.fill"
        case .cruise: return "ferry.fill"
        case .vacationPackage: return "beach.umbrella.fill"
        case .carRental: return "car.fill"
        case .amtrakTrain: return "train.side.front.car"
        case .travelInsurance: return "shield.checkerboard"
        case .visaAssistance: return "doc.text.fill"
        }
    }
}

public enum LeadStatus: String, Codable, CaseIterable, Identifiable {
    case new = "New Inquiry"
    case contactAttempted = "Contact Attempted"
    case quoteSent = "Quote Sent"
    case booked = "Booked & Paid"
    case lost = "Lost / Closed"

    public var id: String { rawValue }

    /// Non-colour differentiator — WCAG 1.4.1. (Audit §9.)
    public var symbolName: String {
        switch self {
        case .new: return "sparkles"
        case .contactAttempted: return "phone.arrow.up.right.fill"
        case .quoteSent: return "paperplane.fill"
        case .booked: return "checkmark.seal.fill"
        case .lost: return "xmark.circle.fill"
        }
    }
}
