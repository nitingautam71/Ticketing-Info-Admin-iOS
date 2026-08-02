import Foundation

// MARK: - Booking Record Model
public struct Booking: Codable, Identifiable, Equatable {
    public let id: String
    public let PNR: String
    public let customerName: String
    public let customerEmail: String
    public let serviceType: ServiceType
    public let origin: String
    public let destination: String
    public let departureDate: Date
    public let returnDate: Date?
    public let totalAmount: Double
    public let commissionAmount: Double
    public let status: BookingStatus
    public let bookingChannel: String
    public let createdAt: Date
    
    public init(
        id: String = UUID().uuidString,
        PNR: String,
        customerName: String,
        customerEmail: String,
        serviceType: ServiceType,
        origin: String,
        destination: String,
        departureDate: Date,
        returnDate: Date? = nil,
        totalAmount: Double,
        commissionAmount: Double,
        status: BookingStatus = .confirmed,
        bookingChannel: String = "Travel Desk Direct",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.PNR = PNR
        self.customerName = customerName
        self.customerEmail = customerEmail
        self.serviceType = serviceType
        self.origin = origin
        self.destination = destination
        self.departureDate = departureDate
        self.returnDate = returnDate
        self.totalAmount = totalAmount
        self.commissionAmount = commissionAmount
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
}

// MARK: - Call Click Telemetry Model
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
        phoneNumber: String = "+1 (707) 781-5595",
        pageUrl: String,
        userAgent: String,
        location: String,
        isConvertedToLead: Bool = false,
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
