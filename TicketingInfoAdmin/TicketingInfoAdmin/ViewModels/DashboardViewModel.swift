import Combine
import Foundation
import SwiftUI

/// Generic load state, so views can render loading, empty, error and loaded
/// distinctly. The audited app had no error path at all — `isLoading` was set
/// true and false inside the same synchronous function, and failure was
/// impossible because nothing could fail. (Audit §8, M-16.)
public enum LoadState<Value>: Equatable where Value: Equatable {
    case idle
    case loading
    case loaded(Value)
    case failed(String, isRetryable: Bool)

    public var value: Value? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    public var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    public var errorMessage: String? {
        if case .failed(let message, _) = self { return message }
        return nil
    }
}

@MainActor
public final class DashboardViewModel: ObservableObject {

    @Published public private(set) var metricsState: LoadState<DashboardMetrics> = .idle
    @Published public private(set) var recentLeads: [Lead] = []
    @Published public private(set) var recentBookings: [Booking] = []
    @Published public private(set) var recentCalls: [CallClick] = []
    @Published public private(set) var lastUpdated: Date?

    /// Drives a visible "sample data" banner so an operator can never mistake
    /// fixtures for measurements. The audited build gave no such signal.
    @Published public private(set) var isShowingSampleData = false

    private let repository: AdminRepository
    private var pollingTask: Task<Void, Never>?

    /// 30s, not the audited 5s. Nothing on this screen changes fast enough to
    /// justify twelve requests a minute against a production server.
    private let pollingInterval: Duration = .seconds(30)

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
        if metricsState.value == nil {
            metricsState = .loading
        }
        await refresh()
    }

    /// Async, so SwiftUI's `.refreshable` keeps its spinner up until the work
    /// finishes. The audited version passed a synchronous function, so the
    /// gesture completed instantly and refreshed nothing. (Audit H-12.)
    public func refresh() async {
        do {
            async let metrics = repository.fetchDashboardMetrics()
            async let leads = repository.fetchRecentLeads(limit: 5)
            async let bookings = repository.fetchRecentBookings(limit: 5)
            async let calls = repository.fetchRecentCalls(limit: 5)

            let (loadedMetrics, loadedLeads, loadedBookings, loadedCalls) =
                try await (metrics, leads, bookings, calls)

            metricsState = .loaded(loadedMetrics)
            recentLeads = loadedLeads
            recentBookings = loadedBookings
            recentCalls = loadedCalls
            lastUpdated = Date()
        } catch let error as APIError {
            metricsState = .failed(
                error.localizedDescription,
                isRetryable: error.isRetryable
            )
        } catch {
            metricsState = .failed(error.localizedDescription, isRetryable: true)
        }
    }

    // MARK: - Polling lifecycle

    /// Starts refreshing on an interval.
    ///
    /// Tied to view lifecycle. The audited view models started repeating `Timer`s
    /// in `init` and never stopped them: they fired every 3 and 5 seconds for the
    /// entire process lifetime, including while backgrounded and while their tab
    /// was offscreen. `deinit { timer?.invalidate() }` could not save it — the
    /// run loop holds a strong reference to a scheduled timer, so `deinit` may
    /// never run at all. (Audit H-11.)
    public func startPolling() {
        stopPolling()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: self?.pollingInterval ?? .seconds(30))
                guard !Task.isCancelled else { return }
                guard let self else { return }

                // Skip polling on a constrained or expensive connection.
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

    // MARK: - Derived display values

    public var lastUpdatedText: String {
        guard let lastUpdated else { return "Not yet loaded" }
        return Formatters.time(lastUpdated)
    }

    public var lastUpdatedAccessibilityText: String {
        guard let lastUpdated else { return "Data not yet loaded" }
        return "Last updated \(Formatters.relative(lastUpdated))"
    }
}
