#if DEBUG
import Foundation

/// Fixture data for development and previews.
///
/// **Compiled out of Release builds entirely.** This is the point of the file.
///
/// In the audited code these values lived in `DashboardViewModel`,
/// `LeadsListView` and `BookingsListView` as production code paths, so the
/// shipping app displayed `totalRevenue: 56490.00` and `Double.random(in: 12...24)`
/// server load as though they were measurements. An operator had no way to tell
/// the difference, and the numbers drifted on a timer specifically to look live.
/// (Audit C-4.)
///
/// Anything here is obviously synthetic on inspection — names are placeholders and
/// `SampleAdminRepository.isSampleData` is surfaced in the UI as a visible banner.
public struct SampleAdminRepository: AdminRepository {

    public static let isSampleData = true

    public init() {}

    /// Small delay so loading and error states are exercised during development
    /// rather than only appearing in production.
    private func simulateLatency() async {
        try? await Task.sleep(nanoseconds: 350_000_000)
    }

    public func fetchDashboardMetrics() async throws -> DashboardMetrics {
        await simulateLatency()
        return DashboardMetrics(
            websiteStatus: .operational,
            todayVisitors: 4120,
            currentLiveVisitors: 52,
            leadsCount: 148,
            phoneCallsCount: 92,
            emailClicksCount: 235,
            bookingsCount: 42,
            totalRevenue: Decimal(56_490),
            currencyCode: "USD",
            pendingRequests: 5,
            recentMessagesCount: 18,
            serverCPUUsage: 14.2,
            serverMemoryUsage: 38.6,
            serverUptimePercentage: 99.99,
            lastUpdated: Date()
        )
    }

    public func fetchRecentLeads(limit: Int) async throws -> [Lead] {
        await simulateLatency()
        return Array(Self.leads.prefix(limit))
    }

    public func fetchRecentBookings(limit: Int) async throws -> [Booking] {
        await simulateLatency()
        return Array(Self.bookings.prefix(limit))
    }

    public func fetchRecentCalls(limit: Int) async throws -> [CallClick] {
        await simulateLatency()
        return Array(Self.calls.prefix(limit))
    }

    public func fetchLiveVisitors() async throws -> [LiveVisitor] {
        await simulateLatency()
        return Self.visitors
    }

    public func fetchLeads(
        page: Int,
        pageSize: Int,
        status: LeadStatus?
    ) async throws -> Paginated<Lead> {
        await simulateLatency()
        let filtered = status.map { s in Self.leads.filter { $0.status == s } } ?? Self.leads
        let start = max(0, (page - 1) * pageSize)
        let slice = Array(filtered.dropFirst(start).prefix(pageSize))
        return Paginated(items: slice, page: page, pageSize: pageSize, totalCount: filtered.count)
    }

    public func fetchBookings(
        page: Int,
        pageSize: Int,
        status: BookingStatus?
    ) async throws -> Paginated<Booking> {
        await simulateLatency()
        let filtered = status.map { s in Self.bookings.filter { $0.status == s } } ?? Self.bookings
        let start = max(0, (page - 1) * pageSize)
        let slice = Array(filtered.dropFirst(start).prefix(pageSize))
        return Paginated(items: slice, page: page, pageSize: pageSize, totalCount: filtered.count)
    }

    // MARK: - Fixtures
    //
    // Single source of truth. Previously duplicated across three files. (Audit M-11.)

    public static let leads: [Lead] = [
        Lead(customerName: "Sample Lead One",
             email: "lead.one@example.com",
             phone: "+1 (555) 010-0001",
             serviceType: .flight,
             destination: "London Heathrow (LHR)",
             travelDates: "Oct 12 – Oct 24",
             paxCount: 2,
             estimatedBudget: Decimal(2_400),
             status: .new),
        Lead(customerName: "Sample Lead Two",
             email: "lead.two@example.com",
             phone: "+1 (555) 010-0002",
             serviceType: .hotel,
             destination: "Tokyo",
             travelDates: "Nov 01 – Nov 08",
             paxCount: 4,
             estimatedBudget: Decimal(4_800),
             status: .quoteSent),
        Lead(customerName: "Sample Lead Three",
             email: "lead.three@example.com",
             phone: "+1 (555) 010-0003",
             serviceType: .cruise,
             destination: "Caribbean",
             travelDates: "Dec 15 – Dec 22",
             paxCount: 2,
             estimatedBudget: Decimal(3_500),
             status: .booked),
        Lead(customerName: "Sample Lead Four",
             email: "lead.four@example.com",
             phone: "+1 (555) 010-0004",
             serviceType: .vacationPackage,
             destination: "Maui, Hawaii",
             travelDates: "Jan 10 – Jan 18",
             paxCount: 3,
             estimatedBudget: Decimal(6_200),
             status: .contactAttempted)
    ]

    public static let bookings: [Booking] = [
        Booking(pnr: "SAMPLE-001",
                customerName: "Sample Customer One",
                customerEmail: "customer.one@example.com",
                serviceType: .flight,
                origin: "San Francisco (SFO)",
                destination: "Paris (CDG)",
                departureDate: Date().addingTimeInterval(86_400 * 14),
                totalAmount: Decimal(1_850),
                commissionAmount: Decimal(220),
                status: .confirmed,
                bookingChannel: "Travel Desk Direct"),
        Booking(pnr: "SAMPLE-002",
                customerName: "Sample Customer Two",
                customerEmail: "customer.two@example.com",
                serviceType: .vacationPackage,
                origin: "New York (JFK)",
                destination: "Honolulu (HNL)",
                departureDate: Date().addingTimeInterval(86_400 * 20),
                totalAmount: Decimal(4_200),
                commissionAmount: Decimal(510),
                status: .pendingPayment,
                bookingChannel: "Web"),
        Booking(pnr: "SAMPLE-003",
                customerName: "Sample Customer Three",
                customerEmail: "customer.three@example.com",
                serviceType: .amtrakTrain,
                origin: "Chicago (CHI)",
                destination: "Seattle (SEA)",
                departureDate: Date().addingTimeInterval(86_400 * 5),
                totalAmount: Decimal(640),
                commissionAmount: Decimal(85),
                status: .cancelled,
                bookingChannel: "Travel Desk Direct")
    ]

    public static let calls: [CallClick] = [
        CallClick(phoneNumber: AppConfiguration.deskPhoneDisplay,
                  pageUrl: "/flights/cheap-flights-to-london",
                  userAgent: "iPhone iOS 18.1 Safari",
                  location: "San Jose, California",
                  isConvertedToLead: true),
        CallClick(phoneNumber: AppConfiguration.deskPhoneDisplay,
                  pageUrl: "/packages/hawaii-all-inclusive",
                  userAgent: "Android 15 Chrome",
                  location: "Dallas, Texas",
                  isConvertedToLead: false)
    ]

    public static let visitors: [LiveVisitor] = [
        LiveVisitor(ipAddress: "203.0.113.10",   // RFC 5737 documentation range
                    country: "United States",
                    countryCode: "US",
                    state: "California",
                    city: "San Francisco",
                    device: "iPhone 16 Pro",
                    deviceCategory: .mobile,
                    os: "iOS 18.2",
                    browser: "Safari",
                    referralSource: "Google Search",
                    currentPage: "/flights/cheap-flights-to-london",
                    entryPage: "/",
                    timeOnPageSeconds: 142,
                    totalSessionDurationSeconds: 310,
                    scrollDepthPercentage: 92,
                    activeAction: .callButtonClicked),
        LiveVisitor(ipAddress: "203.0.113.24",
                    country: "United States",
                    countryCode: "US",
                    state: "New York",
                    city: "New York City",
                    device: "MacBook Pro",
                    deviceCategory: .desktop,
                    os: "macOS Sequoia",
                    browser: "Chrome 131",
                    referralSource: "Direct Link",
                    currentPage: "/cruises/caribbean-deals",
                    entryPage: "/cruises",
                    timeOnPageSeconds: 88,
                    totalSessionDurationSeconds: 240,
                    scrollDepthPercentage: 78,
                    activeAction: .quoteSubmitted),
        LiveVisitor(ipAddress: "203.0.113.55",
                    country: "United States",
                    countryCode: "US",
                    state: "Texas",
                    city: "Austin",
                    device: "iPad Air",
                    deviceCategory: .tablet,
                    os: "iPadOS 18.1",
                    browser: "Safari",
                    referralSource: "Bing Ads",
                    currentPage: "/hotels/miami-beach-luxury",
                    entryPage: "/hotels",
                    timeOnPageSeconds: 45,
                    totalSessionDurationSeconds: 110,
                    scrollDepthPercentage: 60),
        LiveVisitor(ipAddress: "203.0.113.91",
                    country: "Canada",
                    countryCode: "CA",
                    state: "Ontario",
                    city: "Toronto",
                    device: "Google Pixel 9",
                    deviceCategory: .mobile,
                    os: "Android 15",
                    browser: "Chrome 130",
                    referralSource: "Facebook Ads",
                    currentPage: "/visas/us-tourist-visa-guide",
                    entryPage: "/visas",
                    timeOnPageSeconds: 215,
                    totalSessionDurationSeconds: 420,
                    scrollDepthPercentage: 98,
                    activeAction: .visaCheckerUsed)
    ]

    public static let user = AdminUser(
        email: "developer@localhost",
        name: "Local Development User",
        role: .analyst,
        isTwoFactorEnabled: false
    )
}
#endif
