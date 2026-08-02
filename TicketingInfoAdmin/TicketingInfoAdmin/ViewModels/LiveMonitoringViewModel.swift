import Combine
import Foundation
import SwiftUI

@MainActor
public final class LiveMonitoringViewModel: ObservableObject {

    @Published public private(set) var state: LoadState<[LiveVisitor]> = .idle
    @Published public private(set) var lastUpdated: Date?
    @Published public private(set) var isShowingSampleData = false

    @Published public var selectedFilter: VisitorFilter = .all
    @Published public var searchQuery = ""

    private let repository: AdminRepository
    private var pollingTask: Task<Void, Never>?
    private let pollingInterval: Duration = .seconds(15)

    public enum VisitorFilter: String, CaseIterable, Identifiable {
        case all = "All Active"
        case desktop = "Desktop"
        case mobile = "Mobile"
        case tablet = "Tablet"
        case activeInquirers = "Inquirers"

        public var id: String { rawValue }
    }

    public init(repository: AdminRepository? = nil) {
        self.repository = repository ?? RepositoryFactory.make()

        #if DEBUG
        self.isShowingSampleData = (self.repository is SampleAdminRepository)
        #endif
    }

    deinit {
        pollingTask?.cancel()
    }

    // MARK: - Loading

    public func load() async {
        if state.value == nil { state = .loading }
        await refresh()
    }

    public func refresh() async {
        do {
            let visitors = try await repository.fetchLiveVisitors()
            state = .loaded(visitors)
            lastUpdated = Date()
        } catch let error as APIError {
            state = .failed(error.localizedDescription, isRetryable: error.isRetryable)
        } catch {
            state = .failed(error.localizedDescription, isRetryable: true)
        }
    }

    // MARK: - Polling lifecycle

    public func startPolling() {
        stopPolling()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: self?.pollingInterval ?? .seconds(15))
                guard !Task.isCancelled, let self else { return }
                guard NetworkMonitor.shared.isConnected,
                      !NetworkMonitor.shared.shouldDeferNonEssentialTraffic else { continue }
                await self.refresh()
            }
        }
    }

    public func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    // MARK: - Derived data

    private var visitors: [LiveVisitor] { state.value ?? [] }

    public var totalActiveCount: Int { visitors.count }

    public var topLocations: [(location: String, count: Int)] {
        Dictionary(grouping: visitors, by: \.displayLocation)
            .map { (location: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.location) > ($1.count, $0.location) }
    }

    public var topPages: [(page: String, count: Int)] {
        Dictionary(grouping: visitors, by: \.currentPage)
            .map { (page: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.page) > ($1.count, $0.page) }
    }

    public var distinctCityCount: Int {
        Set(visitors.map(\.displayLocation)).count
    }

    /// Filtering now uses the server-supplied `deviceCategory`.
    ///
    /// The audited implementation inferred category by substring-matching a
    /// free-text device name — `device.contains("Mac") || device.contains("Windows")`
    /// for desktop. An iPad, a Linux desktop, or any unrecognised device string
    /// matched no filter and silently vanished from every view except "All".
    public var filteredVisitors: [LiveVisitor] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = trimmed.lowercased()

        return visitors.filter { visitor in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all:
                matchesFilter = true
            case .desktop:
                matchesFilter = visitor.deviceCategory == .desktop
            case .mobile:
                matchesFilter = visitor.deviceCategory == .mobile
            case .tablet:
                matchesFilter = visitor.deviceCategory == .tablet
            case .activeInquirers:
                matchesFilter = visitor.activeAction != nil
            }

            guard matchesFilter else { return false }
            guard !query.isEmpty else { return true }

            return visitor.ipAddress.lowercased().contains(query)
                || visitor.city.lowercased().contains(query)
                || visitor.state.lowercased().contains(query)
                || visitor.country.lowercased().contains(query)
                || visitor.currentPage.lowercased().contains(query)
                || visitor.referralSource.lowercased().contains(query)
        }
    }

    /// Distinguishes "no visitors at all" from "none match your filter", so the
    /// empty state can say something useful instead of showing a blank list.
    public var emptyStateReason: EmptyStateReason? {
        guard case .loaded = state else { return nil }
        if visitors.isEmpty { return .noVisitors }
        if filteredVisitors.isEmpty { return .noMatches }
        return nil
    }

    public enum EmptyStateReason {
        case noVisitors
        case noMatches

        public var title: String {
            switch self {
            case .noVisitors: return "No active visitors"
            case .noMatches: return "No matching visitors"
            }
        }

        public var message: String {
            switch self {
            case .noVisitors:
                return "Nobody is browsing the site right now. This view updates automatically."
            case .noMatches:
                return "Try a different search term or filter."
            }
        }

        public var symbolName: String {
            switch self {
            case .noVisitors: return "person.slash"
            case .noMatches: return "magnifyingglass"
            }
        }
    }
}
