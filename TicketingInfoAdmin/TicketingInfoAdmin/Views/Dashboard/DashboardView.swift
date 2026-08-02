import SwiftUI

public struct DashboardView: View {

    @StateObject private var viewModel = DashboardViewModel()
    @EnvironmentObject private var authService: AuthenticationService
    @Environment(\.scenePhase) private var scenePhase

    @State private var showLogoutConfirmation = false

    public init() {}

    public var body: some View {
        NavigationStack {
            Group {
                switch viewModel.metricsState {
                case .idle, .loading:
                    LoadingStateView(message: "Loading dashboard…")

                case .failed(let message, let isRetryable):
                    ScrollView {
                        ErrorStateView(
                            message: message,
                            isRetryable: isRetryable,
                            retryAction: { await viewModel.refresh() }
                        )
                    }

                case .loaded(let metrics):
                    content(for: metrics)
                }
            }
            .navigationTitle("Admin Dashboard")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        showLogoutConfirmation = true
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundStyle(.red)
                    }
                    // The audited logout control was an unlabelled glyph, so
                    // VoiceOver announced nothing meaningful for a destructive
                    // action. (Audit §9.)
                    .accessibilityLabel("Sign out")
                    .accessibilityHint("Ends your session and returns to the sign-in screen")
                }
            }
            .confirmationDialog(
                "Sign out of the admin console?",
                isPresented: $showLogoutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Sign Out", role: .destructive) {
                    Task { await authService.logout() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You'll need your password or biometrics to sign back in.")
            }
            .refreshable {
                // Async, so the spinner stays up for the real duration of the
                // work. The audited version passed a synchronous function and the
                // gesture completed instantly. (Audit H-12.)
                await viewModel.refresh()
            }
            .task {
                await viewModel.load()
                viewModel.startPolling()
            }
            .onDisappear {
                viewModel.stopPolling()
            }
            .onChange(of: scenePhase) { _, phase in
                // Polling stops when the app is not frontmost. The audited timers
                // ran for the entire process lifetime regardless. (Audit H-11.)
                phase == .active ? viewModel.startPolling() : viewModel.stopPolling()
            }
        }
    }

    // MARK: - Loaded content

    @ViewBuilder
    private func content(for metrics: DashboardMetrics) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 20) {
                #if DEBUG
                if viewModel.isShowingSampleData {
                    SampleDataBanner()
                }
                #endif

                OfflineBanner()

                statusBanner(for: metrics)

                metricsGrid(for: metrics)

                ServerHealthCardView(metrics: metrics)
                    .padding(.horizontal, 16)

                quickActions

                recentLeadsSection
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Sections

    private func statusBanner(for metrics: DashboardMetrics) -> some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "person.3.fill")
                    .font(.caption)
                    .accessibilityHidden(true)
                Text("\(Formatters.decimal(metrics.currentLiveVisitors)) live")
                    .font(.subheadline)
                    .fontWeight(.bold)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.green.opacity(0.14), in: Capsule())
            .foregroundStyle(.green)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(metrics.currentLiveVisitors) visitors active now")

            Spacer()

            Text("Updated \(viewModel.lastUpdatedText)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityLabel(viewModel.lastUpdatedAccessibilityText)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func metricsGrid(for metrics: DashboardMetrics) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150), spacing: 14)],
            spacing: 14
        ) {
            MetricCardView(
                title: "Today's Visitors",
                value: Formatters.decimal(metrics.todayVisitors),
                subtitle: "Unique sessions",
                iconName: "person.3.fill",
                accentColor: .blue
            )

            MetricCardView(
                title: "Revenue",
                value: Formatters.compactCurrency(metrics.totalRevenue, code: metrics.currencyCode),
                subtitle: "Confirmed bookings today",
                iconName: "dollarsign.circle.fill",
                accentColor: .green,
                accessibilityValue: Formatters.currency(metrics.totalRevenue, code: metrics.currencyCode)
            )

            MetricCardView(
                title: "Leads",
                value: Formatters.decimal(metrics.leadsCount),
                subtitle: "Flight, hotel & package inquiries",
                iconName: "person.crop.circle.badge.plus",
                accentColor: .orange
            )

            MetricCardView(
                title: "Call Desk Clicks",
                value: Formatters.decimal(metrics.phoneCallsCount),
                subtitle: "Direct taps to \(AppConfiguration.deskPhoneDisplay)",
                iconName: "phone.bubble.left.fill",
                accentColor: .purple
            )
        }
        .padding(.horizontal, 16)
    }

    /// The audited version had two buttons here. "Scan Passport / Ticket" set
    /// `showScanDocument = true` with nothing bound to that state — a prominent
    /// primary action wired to nothing. (Audit M-3.) It is removed rather than
    /// faked; document scanning needs a real `VisionKit` implementation and a
    /// destination for the output.
    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Actions")
                .font(.headline)
                .padding(.horizontal, 16)

            Button {
                if let url = URL(string: "tel:\(AppConfiguration.deskPhoneNumber)") {
                    UIApplication.shared.open(url)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                    // Fixes "Call Desk Desk" in the audited string. (Audit L-2.)
                    Text("Call the Desk (\(AppConfiguration.deskPhoneDisplay))")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(16)
                .frame(minHeight: 44)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 16)
            .accessibilityLabel("Call the travel desk at \(AppConfiguration.deskPhoneDisplay)")
        }
    }

    private var recentLeadsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Inquiries")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    LeadsListView()
                } label: {
                    Text("See All")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.orange)
                }
                .accessibilityHint("Opens the full leads list")
            }
            .padding(.horizontal, 16)

            if viewModel.recentLeads.isEmpty {
                EmptyStateView(
                    title: "No recent inquiries",
                    message: "New customer inquiries will appear here as they arrive.",
                    symbolName: "tray"
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(viewModel.recentLeads) { lead in
                        RecentLeadRow(lead: lead)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - Row

private struct RecentLeadRow: View {
    let lead: Lead

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(lead.customerName)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text("\(lead.serviceType.rawValue) • \(lead.destination)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 6) {
                Text(Formatters.currency(lead.estimatedBudget, code: lead.currencyCode))
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(.green)

                StatusBadge(
                    text: lead.status.rawValue,
                    symbolName: lead.status.symbolName,
                    tint: lead.status.tint
                )
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // One coherent announcement instead of six fragments read in layout order.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            """
            \(lead.customerName). \(lead.serviceType.rawValue) to \(lead.destination). \
            Estimated budget \(Formatters.currency(lead.estimatedBudget, code: lead.currencyCode)). \
            Status: \(lead.status.rawValue).
            """
        )
    }
}
