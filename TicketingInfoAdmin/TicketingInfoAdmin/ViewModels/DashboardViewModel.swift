import Foundation
import Combine
import SwiftUI

@MainActor
public final class DashboardViewModel: ObservableObject {
    @Published public private(set) var metrics: DashboardMetrics = DashboardMetrics()
    @Published public private(set) var recentLeads: [Lead] = []
    @Published public private(set) var recentBookings: [Booking] = []
    @Published public private(set) var recentCalls: [CallClick] = []
    @Published public var isLoading: Bool = false
    @Published public var isRefreshing: Bool = false
    @Published public var lastUpdatedText: String = "Just now"
    
    private var timer: Timer?
    
    public init() {
        fetchDashboardData()
        startLiveRefreshTimer()
    }
    
    deinit {
        timer?.invalidate()
    }
    
    public func startLiveRefreshTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshLiveTelemetry()
            }
        }
    }
    
    public func fetchDashboardData() {
        isLoading = true
        
        // Mock data initialization matching live Ticketing-Info platform state
        self.metrics = DashboardMetrics(
            websiteStatus: .operational,
            todayVisitors: 4120,
            currentLiveVisitors: 52,
            leadsCount: 148,
            phoneCallsCount: 92,
            emailClicksCount: 235,
            bookingsCount: 42,
            totalRevenue: 56490.00,
            pendingRequests: 5,
            recentMessagesCount: 18,
            serverCPUUsage: 14.2,
            serverMemoryUsage: 38.6,
            serverUptimePercentage: 99.99
        )
        
        self.recentLeads = [
            Lead(customerName: "Sarah Jenkins", email: "s.jenkins@gmail.com", phone: "+1 (415) 892-1044", serviceType: .flight, destination: "London Heathrow (LHR)", travelDates: "Oct 12 - Oct 24", paxCount: 2, estimatedBudget: 2400.00, status: .new),
            Lead(customerName: "Michael Chang", email: "m.chang@techcorp.com", phone: "+1 (650) 321-9981", serviceType: .hotel, destination: "Tokyo Disney Resort", travelDates: "Nov 01 - Nov 08", paxCount: 4, estimatedBudget: 4800.00, status: .quoteSent),
            Lead(customerName: "David Miller", email: "dmiller@yahoo.com", phone: "+1 (707) 554-1234", serviceType: .cruise, destination: "Caribbean Royal Excursion", travelDates: "Dec 15 - Dec 22", paxCount: 2, estimatedBudget: 3500.00, status: .booked)
        ]
        
        self.recentBookings = [
            Booking(PNR: "TI-88921", customerName: "Emma Watson", customerEmail: "emma.w@outlook.com", serviceType: .flight, origin: "San Francisco (SFO)", destination: "Paris (CDG)", departureDate: Date().addingTimeInterval(86400 * 14), totalAmount: 1850.00, commissionAmount: 220.00, status: .confirmed),
            Booking(PNR: "TI-99104", customerName: "Robert Vance", customerEmail: "vance.r@corp.org", serviceType: .vacationPackage, origin: "New York (JFK)", destination: "Honolulu (HNL)", departureDate: Date().addingTimeInterval(86400 * 20), totalAmount: 4200.00, commissionAmount: 510.00, status: .confirmed)
        ]
        
        self.recentCalls = [
            CallClick(phoneNumber: "+1 (707) 781-5595", pageUrl: "/flights/cheap-flights-to-london", userAgent: "iPhone iOS 18.1 Safari", location: "San Jose, California", isConvertedToLead: true),
            CallClick(phoneNumber: "+1 (707) 781-5595", pageUrl: "/packages/hawaii-all-inclusive", userAgent: "Android 15 Chrome", location: "Dallas, Texas", isConvertedToLead: false)
        ]
        
        isLoading = false
    }
    
    public func refreshLiveTelemetry() {
        let deltaVisitors = Int.random(in: -3...5)
        let newLiveCount = max(10, self.metrics.currentLiveVisitors + deltaVisitors)
        let updatedTotalVisitors = self.metrics.todayVisitors + max(0, deltaVisitors)
        
        self.metrics = DashboardMetrics(
            websiteStatus: self.metrics.websiteStatus,
            todayVisitors: updatedTotalVisitors,
            currentLiveVisitors: newLiveCount,
            leadsCount: self.metrics.leadsCount,
            phoneCallsCount: self.metrics.phoneCallsCount,
            emailClicksCount: self.metrics.emailClicksCount,
            bookingsCount: self.metrics.bookingsCount,
            totalRevenue: self.metrics.totalRevenue,
            pendingRequests: self.metrics.pendingRequests,
            recentMessagesCount: self.metrics.recentMessagesCount,
            serverCPUUsage: Double.random(in: 12.0...24.0),
            serverMemoryUsage: Double.random(in: 36.0...44.0),
            serverUptimePercentage: 99.99,
            lastUpdated: Date()
        )
        
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        self.lastUpdatedText = formatter.string(from: Date())
    }
}
