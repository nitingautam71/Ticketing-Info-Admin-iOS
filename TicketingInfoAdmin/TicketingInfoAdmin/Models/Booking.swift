import Foundation

// MARK: - Booking

public struct Booking: Codable, Identifiable, Equatable {
    public let id: String
    /// Renamed from `PNR`. Swift API Design Guidelines call for lowerCamelCase on
    /// properties regardless of the term's origin as an acronym. (Audit L-1.)
    public let pnr: String
    public let customerName: String
    public let customerEmail: String
    public let serviceType: ServiceType
    public let origin: String
    public let destination: String
    public let departureDate: Date
    public let returnDate: Date?
    /// `Decimal`, not `Double`. Binary floating point cannot represent decimal
    /// currency exactly, and this value is summed into a revenue total.
    public let totalAmount: Decimal
    public let commissionAmount: Decimal
    public let currencyCode: String
    public let status: BookingStatus
    public let bookingChannel: String
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        pnr: String,
        customerName: String,
        customerEmail: String,
        serviceType: ServiceType,
        origin: String,
        destination: String,
        departureDate: Date,
        returnDate: Date? = nil,
        totalAmount: Decimal,
        commissionAmount: Decimal,
        currencyCode: String = "USD",
        status: BookingStatus,
        bookingChannel: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.pnr = pnr
        self.customerName = customerName
        self.customerEmail = customerEmail
        self.serviceType = serviceType
        self.origin = origin
        self.destination = destination
        self.departureDate = departureDate
        self.returnDate = returnDate
        self.totalAmount = totalAmount
        self.commissionAmount = commissionAmount
        self.currencyCode = currencyCode
        self.status = status
        self.bookingChannel = bookingChannel
        self.createdAt = createdAt
    }
}

public enum BookingStatus: String, Codable, CaseIterable {
    case pendingPayment = "Pending Payment"
    case confirmed = "Confirmed & Ticketed"
    case completed = "Completed"
    case cancelled = "Cancelled"
    case refunded = "Refunded"

    /// Icon so status is legible without colour. The audited list rendered every
    /// booking's status in green regardless of value — a cancelled booking looked
    /// identical to a confirmed one. (Audit §9.)
    public var symbolName: String {
        switch self {
        case .pendingPayment: return "clock.fill"
        case .confirmed: return "checkmark.seal.fill"
        case .completed: return "checkmark.circle.fill"
        case .cancelled: return "xmark.circle.fill"
        case .refunded: return "arrow.uturn.backward.circle.fill"
        }
    }
}

// MARK: - Call click telemetry

public struct CallClick: Codable, Identifiable, Equatable {
    public let id: String
    public let phoneNumber: String
    public let pageUrl: String
    public let userAgent: String
    public let location: String
    public let isConvertedToLead: Bool
    public let timestamp: Date

    public init(
        id: String = UUID().uuidString,
        phoneNumber: String,
        pageUrl: String,
        userAgent: String,
        location: String,
        isConvertedToLead: Bool,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.phoneNumber = phoneNumber
        self.pageUrl = pageUrl
        self.userAgent = userAgent
        self.location = location
        self.isConvertedToLead = isConvertedToLead
        self.timestamp = timestamp
    }
}
