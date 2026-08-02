import Foundation

// MARK: - Lead & Customer Inquiry Model
public struct Lead: Codable, Identifiable, Equatable {
    public let id: String
    public let customerName: String
    public let email: String
    public let phone: String
    public let serviceType: ServiceType
    public let destination: String
    public let travelDates: String
    public let paxCount: Int
    public let estimatedBudget: Double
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
        estimatedBudget: Double,
        status: LeadStatus = .new,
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
        self.status = status
        self.assignedAgentId = assignedAgentId
        self.notes = notes
        self.createdAt = createdAt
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
}

public enum LeadStatus: String, Codable, CaseIterable {
    case new = "New Inquiry"
    case contactAttempted = "Contact Attempted"
    case quoteSent = "Quote Sent"
    case booked = "Booked & Paid"
    case lost = "Lost / Closed"
}
