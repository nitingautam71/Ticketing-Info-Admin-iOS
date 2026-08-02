import SwiftUI

public struct LiveMonitoringView: View {

    @StateObject private var viewModel = LiveMonitoringViewModel()
    @EnvironmentObject private var authService: AuthenticationService
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                #if DEBUG
                if viewModel.isShowingSampleData {
                    SampleDataBanner()
                }
                #endif

                OfflineBanner()

                headerStats

                content
            }
            .navigationTitle("Live Telemetry")
            .navigationBarTitleDisplayMode(.inline)
            // `.searchable` replaces the hand-rolled search bar, which was a
            // plain TextField in an HStack — no system search semantics, no
            // scroll-to-dismiss, no accessibility traits, and a clear button
            // below the 44pt touch target. (Audit §8, §9.)
            .searchable(
                text: $viewModel.searchQuery,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search IP, city, or page"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    filterMenu
                }
            }
            .task {
                await viewModel.load()
                viewModel.startPolling()
            }
            .onDisappear { viewModel.stopPolling() }
            .onChange(of: scenePhase) { _, phase in
                phase == .active ? viewModel.startPolling() : viewModel.stopPolling()
            }
            .refreshable { await viewModel.refresh() }
            .onAppear { authService.recordActivity() }
        }
    }

    // MARK: - Header

    private var headerStats: some View {
        HStack(spacing: 20) {
            statBlock(
                value: "\(viewModel.totalActiveCount)",
                label: "Active now",
                tint: .green,
                accessibilityText: "\(viewModel.totalActiveCount) visitors active now"
            )

            Divider().frame(height: 36)

            statBlock(
                value: "\(viewModel.distinctCityCount)",
                label: "Cities",
                tint: .primary,
                accessibilityText: "\(viewModel.distinctCityCount) distinct cities"
            )

            Spacer()
        }
        .padding()
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private func statBlock(
        value: String,
        label: String,
        tint: Color,
        accessibilityText: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2)          // Scales, unlike the audited .system(size: 28)
                .fontWeight(.bold)
                .fontDesign(.rounded)
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var filterMenu: some View {
        Menu {
            Picker("Filter", selection: $viewModel.selectedFilter) {
                ForEach(LiveMonitoringViewModel.VisitorFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
        } label: {
            Image(systemName: viewModel.selectedFilter == .all
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter visitors")
        .accessibilityValue(viewModel.selectedFilter.rawValue)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            LoadingStateView(message: "Loading live telemetry…")
            Spacer()

        case .failed(let message, let isRetryable):
            ScrollView {
                ErrorStateView(
                    message: message,
                    isRetryable: isRetryable,
                    retryAction: { await viewModel.refresh() }
                )
            }

        case .loaded:
            if let reason = viewModel.emptyStateReason {
                EmptyStateView(
                    title: reason.title,
                    message: reason.message,
                    symbolName: reason.symbolName
                )
                Spacer()
            } else {
                List {
                    Section("Active Visitors") {
                        ForEach(viewModel.filteredVisitors) { visitor in
                            VisitorRowView(visitor: visitor)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}

// MARK: - Row

public struct VisitorRowView: View {

    public let visitor: LiveVisitor

    public init(visitor: LiveVisitor) {
        self.visitor = visitor
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    // `flagEmoji` is now optional and validated on the model. The
                    // audited view force-unwrapped `UnicodeScalar(base + v.value)!`
                    // inline, which crashes on any country code that is not two
                    // ASCII letters. (Audit M-9.)
                    if let flag = visitor.flagEmoji {
                        Text(flag)
                            .font(.title3)
                            .accessibilityHidden(true)
                    }
                    Text(visitor.displayLocation)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                }

                Spacer(minLength: 8)

                Text(Formatters.duration(seconds: visitor.timeOnPageSeconds))
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.12), in: Capsule())
                    .foregroundStyle(.blue)
            }

            HStack(spacing: 12) {
                Label(visitor.currentPage, systemImage: "link")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 8)

                Label(visitor.device, systemImage: visitor.deviceCategory.symbolName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if let action = visitor.activeAction {
                Label(action.rawValue, systemImage: action.symbolName)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.14), in: Capsule())
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }

    private var accessibilityDescription: String {
        var parts = [
            "Visitor in \(visitor.displayLocation), \(visitor.country)",
            "on \(visitor.device)",
            "viewing \(visitor.currentPage)",
            "for \(Formatters.spokenDuration(seconds: visitor.timeOnPageSeconds))",
            "referred by \(visitor.referralSource)"
        ]
        if let action = visitor.activeAction {
            parts.append("Recent action: \(action.rawValue)")
        }
        return parts.joined(separator: ", ") + "."
    }
}
