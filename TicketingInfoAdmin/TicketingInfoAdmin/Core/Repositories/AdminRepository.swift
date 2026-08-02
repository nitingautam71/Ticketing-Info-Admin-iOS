import Foundation

/// Data access seam.
///
/// The audited view models built their own fixtures inline — the same three leads
/// and two bookings appeared independently in `DashboardViewModel`,
/// `LeadsListView` and `BookingsListView`, free to drift apart. (Audit M-11.)
/// More seriously, there was no seam at all: no way to supply real data, and no
/// way to test a view model without the fixtures baked into it. (Audit M-12.)
public protocol AdminRepository: Sendable {
    func fetchDashboardMetrics() async throws -> DashboardMetrics
    func fetchRecentLeads(limit: Int) async throws -> [Lead]
    func fetchRecentBookings(limit: Int) async throws -> [Booking]
    func fetchRecentCalls(limit: Int) async throws -> [CallClick]
    func fetchLiveVisitors() async throws -> [LiveVisitor]
    func fetchLeads(page: Int, pageSize: Int, status: LeadStatus?) async throws -> Paginated<Lead>
    func fetchBookings(page: Int, pageSize: Int, status: BookingStatus?) async throws -> Paginated<Booking>
}

// MARK: - Live implementation

/// API-backed repository.
///
/// Every method currently throws `APIError.backendNotConfigured`, because
/// `AppConfiguration.isBackendConfigured` is false and the endpoint contract is
/// not yet known. The request shapes below are the intended structure, not
/// verified paths — see AUDIT_REPORT.md §12. Flipping the flag without checking
/// them against the API documentation would reproduce exactly the problem this
/// audit found: code that looks correct and reports fiction.
public struct LiveAdminRepository: AdminRepository {

    private let api: APIClient

    public init(api: APIClient = APIService.shared) {
        self.api = api
    }

    public func fetchDashboardMetrics() async throws -> DashboardMetrics {
        try await api.send(APIRequest(path: "dashboard/metrics"), as: DashboardMetrics.self)
    }

    public func fetchRecentLeads(limit: Int) async throws -> [Lead] {
        try await api.send(
            APIRequest(path: "leads/recent",
                       queryItems: [.init(name: "limit", value: String(limit))]),
            as: [Lead].self
        )
    }

    public func fetchRecentBookings(limit: Int) async throws -> [Booking] {
        try await api.send(
            APIRequest(path: "bookings/recent",
                       queryItems: [.init(name: "limit", value: String(limit))]),
            as: [Booking].self
        )
    }

    public func fetchRecentCalls(limit: Int) async throws -> [CallClick] {
        try await api.send(
            APIRequest(path: "telemetry/call-clicks",
                       queryItems: [.init(name: "limit", value: String(limit))]),
            as: [CallClick].self
        )
    }

    public func fetchLiveVisitors() async throws -> [LiveVisitor] {
        try await api.send(APIRequest(path: "telemetry/live-visitors"), as: [LiveVisitor].self)
    }

    public func fetchLeads(
        page: Int,
        pageSize: Int,
        status: LeadStatus?
    ) async throws -> Paginated<Lead> {
        var query: [URLQueryItem] = [
            .init(name: "page", value: String(page)),
            .init(name: "page_size", value: String(pageSize))
        ]
        if let status {
            query.append(.init(name: "status", value: status.rawValue))
        }
        return try await api.send(APIRequest(path: "leads", queryItems: query),
                                  as: Paginated<Lead>.self)
    }

    public func fetchBookings(
        page: Int,
        pageSize: Int,
        status: BookingStatus?
    ) async throws -> Paginated<Booking> {
        var query: [URLQueryItem] = [
            .init(name: "page", value: String(page)),
            .init(name: "page_size", value: String(pageSize))
        ]
        if let status {
            query.append(.init(name: "status", value: status.rawValue))
        }
        return try await api.send(APIRequest(path: "bookings", queryItems: query),
                                  as: Paginated<Booking>.self)
    }
}

// MARK: - Repository selection

public enum RepositoryFactory {
    /// Returns the sample repository only in DEBUG builds without a backend.
    ///
    /// A Release build with no backend gets `LiveAdminRepository`, which throws
    /// and drives a visible error state. It does **not** silently fall back to
    /// invented figures — that behaviour is the whole of audit finding C-4.
    @MainActor
    public static func make() -> AdminRepository {
        #if DEBUG
        if !AppConfiguration.isBackendConfigured {
            return SampleAdminRepository()
        }
        #endif
        return LiveAdminRepository()
    }
}
