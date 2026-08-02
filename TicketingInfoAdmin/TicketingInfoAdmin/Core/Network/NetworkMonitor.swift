import Combine
import Foundation
import Network

/// Connectivity monitoring.
///
/// The audited app had none — no reachability, no cache, no retry, no offline
/// messaging. A failed load showed a blank white view with no explanation.
/// (Audit M-14.)
///
/// - Note: Deliberately **not** `@MainActor`-isolated. SwiftUI evaluates a
///   `View`'s stored-property initialisers in a nonisolated context, so
///   `@ObservedObject private var monitor = NetworkMonitor.shared` would fail to
///   compile against a main-actor-isolated `shared`. Publishing is instead
///   hopped to the main queue explicitly below, which gives the same guarantee
///   that `@Published` mutations reach subscribers on the main thread.
public final class NetworkMonitor: ObservableObject {

    public static let shared = NetworkMonitor()

    @Published public private(set) var isConnected = true
    @Published public private(set) var isExpensive = false
    @Published public private(set) var isConstrained = false

    /// Set once connectivity has actually been observed, so the UI does not flash
    /// an offline banner during the moment before the first path update arrives.
    @Published public private(set) var hasDeterminedInitialState = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "org.ticketing-info.admin.network-monitor")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            // pathUpdateHandler fires on `queue`, so the hop to main is required
            // before touching @Published.
            DispatchQueue.main.async {
                guard let self else { return }
                self.isConnected = path.status == .satisfied
                self.isExpensive = path.isExpensive
                self.isConstrained = path.isConstrained
                self.hasDeterminedInitialState = true
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    /// True when the network is usable but the user is likely paying for it or
    /// is in Low Data Mode — a reason to skip background polling.
    public var shouldDeferNonEssentialTraffic: Bool {
        isConstrained || isExpensive
    }
}
