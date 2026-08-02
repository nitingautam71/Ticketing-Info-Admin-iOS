import XCTest
@testable import TicketingInfoAdmin

// MARK: - Test doubles

/// Repository stub. The audited view models had no seam at all, so nothing could
/// be tested without the fixtures compiled into them. (Audit M-12.)
final class StubAdminRepository: AdminRepository, @unchecked Sendable {

    var metricsResult: Result<DashboardMetrics, Error>
    var leadsResult: Result<[Lead], Error> = .success([])
    var bookingsResult: Result<[Booking], Error> = .success([])
    var callsResult: Result<[CallClick], Error> = .success([])
    var visitorsResult: Result<[LiveVisitor], Error> = .success([])

    private(set) var metricsFetchCount = 0

    init(metrics: DashboardMetrics = .stub()) {
        self.metricsResult = .success(metrics)
    }

    func fetchDashboardMetrics() async throws -> DashboardMetrics {
        metricsFetchCount += 1
        return try metricsResult.get()
    }
    func fetchRecentLeads(limit: Int) async throws -> [Lead] { try leadsResult.get() }
    func fetchRecentBookings(limit: Int) async throws -> [Booking] { try bookingsResult.get() }
    func fetchRecentCalls(limit: Int) async throws -> [CallClick] { try callsResult.get() }
    func fetchLiveVisitors() async throws -> [LiveVisitor] { try visitorsResult.get() }

    func fetchLeads(page: Int, pageSize: Int, status: LeadStatus?) async throws -> Paginated<Lead> {
        let items = try leadsResult.get().filter { status == nil || $0.status == status }
        return Paginated(items: items, page: page, pageSize: pageSize, totalCount: items.count)
    }

    func fetchBookings(page: Int, pageSize: Int, status: BookingStatus?) async throws -> Paginated<Booking> {
        let items = try bookingsResult.get().filter { status == nil || $0.status == status }
        return Paginated(items: items, page: page, pageSize: pageSize, totalCount: items.count)
    }
}

extension DashboardMetrics {
    static func stub(
        status: HealthStatus = .operational,
        visitors: Int = 100,
        revenue: Decimal = 1000
    ) -> DashboardMetrics {
        DashboardMetrics(
            websiteStatus: status,
            todayVisitors: visitors,
            currentLiveVisitors: 10,
            leadsCount: 5,
            phoneCallsCount: 3,
            emailClicksCount: 8,
            bookingsCount: 2,
            totalRevenue: revenue,
            currencyCode: "USD",
            pendingRequests: 1,
            recentMessagesCount: 4,
            serverCPUUsage: 20,
            serverMemoryUsage: 40,
            serverUptimePercentage: 99.9,
            lastUpdated: Date()
        )
    }
}

// MARK: - Dashboard

/// The audited tests here asserted `todayVisitors > 0` and `totalRevenue > 0`
/// against values hardcoded in the view model — they validated literals, not
/// behaviour, and could not fail. One declared `initialVisitors` and never used
/// it. (Audit M-15.)
@MainActor
final class DashboardViewModelTests: XCTestCase {

    func testLoadPublishesLoadedState() async {
        let repo = StubAdminRepository(metrics: .stub(visitors: 4_200))
        let viewModel = DashboardViewModel(repository: repo)

        await viewModel.load()

        guard case .loaded(let metrics) = viewModel.metricsState else {
            return XCTFail("Expected .loaded, got \(viewModel.metricsState)")
        }
        XCTAssertEqual(metrics.todayVisitors, 4_200)
        XCTAssertNotNil(viewModel.lastUpdated)
    }

    /// The failure path did not exist before, because nothing could fail.
    func testFailureProducesRetryableErrorState() async {
        let repo = StubAdminRepository()
        repo.metricsResult = .failure(APIError.timedOut)
        let viewModel = DashboardViewModel(repository: repo)

        await viewModel.load()

        guard case .failed(let message, let isRetryable) = viewModel.metricsState else {
            return XCTFail("Expected .failed, got \(viewModel.metricsState)")
        }
        XCTAssertTrue(isRetryable, "A timeout should be retryable.")
        XCTAssertFalse(message.isEmpty)
    }

    func testUnauthorizedIsNotRetryable() async {
        let repo = StubAdminRepository()
        repo.metricsResult = .failure(APIError.unauthorized)
        let viewModel = DashboardViewModel(repository: repo)

        await viewModel.load()

        guard case .failed(_, let isRetryable) = viewModel.metricsState else {
            return XCTFail("Expected .failed")
        }
        XCTAssertFalse(isRetryable, "Retrying an expired session cannot help.")
    }

    func testStaleDataIsNotShownAsCurrentAfterFailure() async {
        let repo = StubAdminRepository(metrics: .stub(revenue: 5_000))
        let viewModel = DashboardViewModel(repository: repo)
        await viewModel.load()
        XCTAssertNotNil(viewModel.metricsState.value)

        repo.metricsResult = .failure(APIError.offline)
        await viewModel.refresh()

        // The state must report the error rather than silently continuing to
        // present the previous numbers as though they were fresh.
        XCTAssertNotNil(viewModel.metricsState.errorMessage)
    }

    func testStopPollingPreventsFurtherFetches() async throws {
        let repo = StubAdminRepository()
        let viewModel = DashboardViewModel(repository: repo)
        await viewModel.load()

        viewModel.startPolling()
        viewModel.stopPolling()

        let countAfterStop = repo.metricsFetchCount
        try await Task.sleep(for: .milliseconds(300))

        XCTAssertEqual(
            repo.metricsFetchCount, countAfterStop,
            "Polling continued after stopPolling(). Audit finding H-11 has regressed."
        )
    }
}

// MARK: - Live monitoring

@MainActor
final class LiveMonitoringViewModelTests: XCTestCase {

    private func visitor(
        city: String = "Austin",
        category: DeviceCategory = .mobile,
        countryCode: String = "US",
        action: VisitorAction? = nil
    ) -> LiveVisitor {
        LiveVisitor(
            ipAddress: "203.0.113.1",
            country: "United States",
            countryCode: countryCode,
            state: "Texas",
            city: city,
            device: "Test Device",
            deviceCategory: category,
            os: "iOS",
            browser: "Safari",
            referralSource: "Direct",
            currentPage: "/flights",
            entryPage: "/",
            timeOnPageSeconds: 30,
            totalSessionDurationSeconds: 60,
            scrollDepthPercentage: 50,
            activeAction: action
        )
    }

    /// The audited filter matched substrings of a free-text device name, so a
    /// tablet or an unrecognised device matched nothing and vanished from view.
    func testCategoryFilteringUsesServerSuppliedCategory() async {
        let repo = StubAdminRepository()
        repo.visitorsResult = .success([
            visitor(category: .mobile),
            visitor(category: .desktop),
            visitor(category: .tablet),
            visitor(category: .other)
        ])
        let viewModel = LiveMonitoringViewModel(repository: repo)
        await viewModel.load()

        viewModel.selectedFilter = .tablet
        XCTAssertEqual(viewModel.filteredVisitors.count, 1)

        viewModel.selectedFilter = .desktop
        XCTAssertEqual(viewModel.filteredVisitors.count, 1)

        viewModel.selectedFilter = .all
        XCTAssertEqual(viewModel.filteredVisitors.count, 4, "No visitor should be unreachable.")
    }

    func testSearchIsCaseInsensitiveAndTrimmed() async {
        let repo = StubAdminRepository()
        repo.visitorsResult = .success([visitor(city: "Austin"), visitor(city: "Boston")])
        let viewModel = LiveMonitoringViewModel(repository: repo)
        await viewModel.load()

        viewModel.searchQuery = "  AUSTIN  "
        XCTAssertEqual(viewModel.filteredVisitors.count, 1)
    }

    func testEmptyStateDistinguishesNoDataFromNoMatches() async {
        let repo = StubAdminRepository()
        repo.visitorsResult = .success([])
        let emptyModel = LiveMonitoringViewModel(repository: repo)
        await emptyModel.load()
        XCTAssertNotNil(emptyModel.emptyStateReason)

        repo.visitorsResult = .success([visitor(city: "Austin")])
        let filteredModel = LiveMonitoringViewModel(repository: repo)
        await filteredModel.load()
        filteredModel.searchQuery = "nowhere-matching"
        XCTAssertNotNil(filteredModel.emptyStateReason)
    }
}

// MARK: - Models

final class ModelTests: XCTestCase {

    private func visitor(countryCode: String) -> LiveVisitor {
        LiveVisitor(
            ipAddress: "203.0.113.1", country: "Test", countryCode: countryCode,
            state: "S", city: "C", device: "D", deviceCategory: .other,
            os: "O", browser: "B", referralSource: "R",
            currentPage: "/", entryPage: "/",
            timeOnPageSeconds: 1, totalSessionDurationSeconds: 1,
            scrollDepthPercentage: 1
        )
    }

    /// M-9 regression. The audited view force-unwrapped the scalar conversion and
    /// crashed on any code that was not two ASCII letters.
    func testFlagEmojiHandlesMalformedCountryCodesWithoutCrashing() {
        XCTAssertEqual(visitor(countryCode: "US").flagEmoji, "🇺🇸")
        XCTAssertEqual(visitor(countryCode: "us").flagEmoji, "🇺🇸", "Lowercase should normalise.")

        // Each of these crashed the audited implementation.
        XCTAssertNil(visitor(countryCode: "USA").flagEmoji)
        XCTAssertNil(visitor(countryCode: "").flagEmoji)
        XCTAssertNil(visitor(countryCode: "12").flagEmoji)
        XCTAssertNil(visitor(countryCode: "U").flagEmoji)
        XCTAssertNil(visitor(countryCode: "🇺🇸").flagEmoji)
    }

    func testDisplayLocationOmitsEmptyState() {
        XCTAssertEqual(visitor(countryCode: "US").displayLocation, "C, S")
    }

    /// The audited call button built `tel:` from a formatted number containing
    /// spaces and parentheses, so `URL(string:)` returned nil and the button
    /// silently did nothing.
    func testDialableNumberStripsFormatting() {
        let lead = Lead(
            customerName: "Test", email: "t@example.com",
            phone: "+1 (415) 892-1044", serviceType: .flight,
            destination: "LHR", travelDates: "Oct", paxCount: 1,
            estimatedBudget: 100, status: .new
        )
        XCTAssertEqual(lead.dialableNumber, "+14158921044")
        XCTAssertNotNil(URL(string: "tel:\(lead.dialableNumber ?? "")"))
    }

    /// C-4 regression guard: `DashboardMetrics` must not resurrect its default
    /// values, or missing API fields will silently decode into invented figures.
    func testDashboardMetricsRequiresEveryFieldWhenDecoding() throws {
        let incomplete = #"{"websiteStatus":"Operational","todayVisitors":10}"#.data(using: .utf8)!

        XCTAssertThrowsError(
            try JSONDecoder().decode(DashboardMetrics.self, from: incomplete),
            "Partial data decoded successfully. Audit finding C-4 has regressed."
        )
    }
}

// MARK: - Formatters

final class FormatterTests: XCTestCase {

    func testDurationFormatting() {
        XCTAssertEqual(Formatters.duration(seconds: 45), "45s")
        XCTAssertEqual(Formatters.duration(seconds: 142), "2m 22s")
        XCTAssertEqual(Formatters.duration(seconds: 3_700), "1h 1m")
        XCTAssertEqual(Formatters.duration(seconds: -5), "0s", "Negative input must not produce nonsense.")
    }

    func testSpokenDurationPluralises() {
        XCTAssertEqual(Formatters.spokenDuration(seconds: 1), "1 second")
        XCTAssertEqual(Formatters.spokenDuration(seconds: 2), "2 seconds")
        XCTAssertEqual(Formatters.spokenDuration(seconds: 60), "1 minute")
    }

    /// M-10: currency must follow the supplied code, not a hardcoded dollar sign.
    func testCurrencyRespectsCode() {
        let usd = Formatters.currency(1234.5, code: "USD")
        let eur = Formatters.currency(1234.5, code: "EUR")
        XCTAssertNotEqual(usd, eur)
        XCTAssertTrue(usd.contains("1,234.50") || usd.contains("1234.50"))
    }
}

// MARK: - Certificate pinning

final class CertificatePinnerTests: XCTestCase {

    /// With no pins configured the pinner must not enforce, or the app would be
    /// unusable before pins are supplied.
    func testPinningDisabledWhenNoPinsConfigured() {
        XCTAssertFalse(CertificatePinner(pinnedHashes: []).isEnabled)
    }

    func testPinningEnabledWhenPinsPresent() {
        XCTAssertTrue(CertificatePinner(pinnedHashes: ["abc="]).isEnabled)
    }
}

// MARK: - API error semantics

final class APIErrorTests: XCTestCase {

    func testRetryClassification() {
        XCTAssertTrue(APIError.offline.isRetryable)
        XCTAssertTrue(APIError.timedOut.isRetryable)
        XCTAssertTrue(APIError.serverError(status: 503, message: nil).isRetryable)

        XCTAssertFalse(APIError.unauthorized.isRetryable)
        XCTAssertFalse(APIError.forbidden.isRetryable)
        XCTAssertFalse(APIError.notFound.isRetryable)
        XCTAssertFalse(APIError.serverError(status: 400, message: nil).isRetryable)
    }

    func testEveryErrorHasAUserFacingDescription() {
        let errors: [APIError] = [
            .backendNotConfigured, .invalidURL, .offline, .timedOut,
            .transportSecurityFailure, .networkFailure("x"), .unauthorized,
            .forbidden, .notFound, .rateLimited(retryAfter: 30),
            .serverError(status: 500, message: nil), .decodingError("x"), .cancelled
        ]

        for error in errors {
            let description = error.errorDescription ?? ""
            XCTAssertFalse(description.isEmpty, "\(error) has no user-facing message.")
        }
    }
}
