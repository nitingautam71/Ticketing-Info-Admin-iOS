import Foundation
import Combine
import SwiftUI

@MainActor
public final class LiveMonitoringViewModel: ObservableObject {
    @Published public private(set) var activeVisitors: [LiveVisitor] = []
    @Published public private(set) var totalActiveCount: Int = 0
    @Published public private(set) var topLocations: [String: Int] = [:]
    @Published public private(set) var topPages: [String: Int] = [:]
    @Published public var selectedFilter: VisitorFilter = .all
    @Published public var searchQuery: String = ""
    
    private var timer: Timer?
    
    public enum VisitorFilter: String, CaseIterable, Identifiable {
        case all = "All Active"
        case desktop = "Desktop"
        case mobile = "Mobile"
        case activeInquirers = "Inquirers"
        
        public var id: String { rawValue }
    }
    
    public init() {
        loadMockLiveTelemetry()
        startLiveStream()
    }
    
    deinit {
        timer?.invalidate()
    }
    
    public func startLiveStream() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateLiveVisitors()
            }
        }
    }
    
    public func loadMockLiveTelemetry() {
        self.activeVisitors = [
            LiveVisitor(ipAddress: "172.56.21.90", country: "United States", countryCode: "US", state: "California", city: "San Francisco", device: "iPhone 16 Pro", os: "iOS 18.2", browser: "Safari", referralSource: "Google Search", currentPage: "/flights/cheap-flights-to-london", entryPage: "/", timeOnPageSeconds: 142, totalSessionDurationSeconds: 310, scrollDepthPercentage: 92, activeAction: .callButtonClicked),
            LiveVisitor(ipAddress: "98.210.14.33", country: "United States", countryCode: "US", state: "New York", city: "New York City", device: "MacBook Pro", os: "macOS Sequoia", browser: "Chrome 131", referralSource: "Direct Link", currentPage: "/cruises/caribbean-deals", entryPage: "/cruises", timeOnPageSeconds: 88, totalSessionDurationSeconds: 240, scrollDepthPercentage: 78, activeAction: .quoteSubmitted),
            LiveVisitor(ipAddress: "64.102.8.12", country: "United States", countryCode: "US", state: "Texas", city: "Austin", device: "iPad Air", os: "iPadOS 18.1", browser: "Safari", referralSource: "Bing Ads", currentPage: "/hotels/miami-beach-luxury", entryPage: "/hotels", timeOnPageSeconds: 45, totalSessionDurationSeconds: 110, scrollDepthPercentage: 60),
            LiveVisitor(ipAddress: "192.168.1.100", country: "Canada", countryCode: "CA", state: "Ontario", city: "Toronto", device: "Google Pixel 9", os: "Android 15", browser: "Chrome 130", referralSource: "Facebook Ads", currentPage: "/visas/us-tourist-visa-guide", entryPage: "/visas", timeOnPageSeconds: 215, totalSessionDurationSeconds: 420, scrollDepthPercentage: 98, activeAction: .visaCheckerUsed)
        ]
        recalculateStats()
    }
    
    public func updateLiveVisitors() {
        var updated = activeVisitors
        if let first = updated.first {
            let newTime = first.timeOnPageSeconds + 3
            updated[0] = LiveVisitor(
                id: first.id,
                ipAddress: first.ipAddress,
                country: first.country,
                countryCode: first.countryCode,
                state: first.state,
                city: first.city,
                device: first.device,
                os: first.os,
                browser: first.browser,
                referralSource: first.referralSource,
                currentPage: first.currentPage,
                entryPage: first.entryPage,
                timeOnPageSeconds: newTime,
                totalSessionDurationSeconds: first.totalSessionDurationSeconds + 3,
                scrollDepthPercentage: min(100, first.scrollDepthPercentage + 1),
                activeAction: first.activeAction
            )
        }
        self.activeVisitors = updated
        recalculateStats()
    }
    
    private func recalculateStats() {
        self.totalActiveCount = activeVisitors.count
        var locs: [String: Int] = [:]
        var pgs: [String: Int] = [:]
        
        for v in activeVisitors {
            let loc = "\(v.city), \(v.state)"
            locs[loc, default: 0] += 1
            pgs[v.currentPage, default: 0] += 1
        }
        self.topLocations = locs
        self.topPages = pgs
    }
    
    public var filteredVisitors: [LiveVisitor] {
        activeVisitors.filter { visitor in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all: matchesFilter = true
            case .desktop: matchesFilter = visitor.device.contains("Mac") || visitor.device.contains("Windows")
            case .mobile: matchesFilter = visitor.device.contains("iPhone") || visitor.device.contains("Android") || visitor.device.contains("Pixel")
            case .activeInquirers: matchesFilter = visitor.activeAction != nil
            }
            
            if searchQuery.isEmpty { return matchesFilter }
            let q = searchQuery.lowercased()
            return matchesFilter && (
                visitor.ipAddress.lowercased().contains(q) ||
                visitor.city.lowercased().contains(q) ||
                visitor.currentPage.lowercased().contains(q) ||
                visitor.country.lowercased().contains(q)
            )
        }
    }
}
