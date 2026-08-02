import XCTest
@testable import TicketingInfoAdmin

@MainActor
final class DashboardViewModelTests: XCTestCase {
    
    func testFetchDashboardData() {
        let viewModel = DashboardViewModel()
        viewModel.fetchDashboardData()
        
        XCTAssertGreaterThan(viewModel.metrics.todayVisitors, 0)
        XCTAssertGreaterThan(viewModel.metrics.totalRevenue, 0)
        XCTAssertFalse(viewModel.recentLeads.isEmpty)
        XCTAssertFalse(viewModel.recentBookings.isEmpty)
    }
    
    func testLiveTelemetryRefresh() {
        let viewModel = DashboardViewModel()
        let initialVisitors = viewModel.metrics.todayVisitors
        
        viewModel.refreshLiveTelemetry()
        
        XCTAssertNotNil(viewModel.metrics.lastUpdated)
        XCTAssertGreaterThanOrEqual(viewModel.metrics.todayVisitors, 0)
    }
}
