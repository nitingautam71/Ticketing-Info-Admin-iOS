import Foundation
import ActivityKit

public struct AdminLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var liveVisitors: Int
        public var todayRevenue: Double
        public var newLeadsCount: Int
        public var statusMessage: String
    }
    
    public var adminName: String
}

public final class LiveActivityManager {
    public static let shared = LiveActivityManager()
    private init() {}
    
    public func startLiveActivity(adminName: String, visitors: Int, revenue: Double, leads: Int) {
        #if os(iOS)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        
        let attributes = AdminLiveActivityAttributes(adminName: adminName)
        let state = AdminLiveActivityAttributes.ContentState(
            liveVisitors: visitors,
            todayRevenue: revenue,
            newLeadsCount: leads,
            statusMessage: "Live Admin Telemetry Active"
        )
        
        do {
            _ = try Activity<AdminLiveActivityAttributes>.request(
                attributes: attributes,
                content: .init(state: state, staleDate: nil)
            )
        } catch {
            print("Failed to start Live Activity: \(error)")
        }
        #endif
    }
}
