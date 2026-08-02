import SwiftUI

/// Leads list.
///
/// The audited version held four hardcoded `Lead` values in `@State` — production
/// code displaying invented customers with invented contact details. Data now
/// comes from the repository, and the `selectedFilter` property that was declared
/// and never read is now actually wired to the list. (Audit C-4, M-4, M-11.)
public struct LeadsListView: View {

    @StateObject private var viewModel = LeadsListViewModel()
    @EnvironmentObject private var authService: AuthenticationService

    public init() {}

    public var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading:
                LoadingStateView(message: "Loading leads…")

            case .failed(let message, let isRetryable):
                ScrollView {
                    ErrorStateView(
                        message: message,
                        isRetryable: isRetryable,
                        retryAction: { await viewModel.load() }
                    )
                }

            case .loaded(let leads):
                if leads.isEmpty {
                    EmptyStateView(
                        title: viewModel.selectedStatus == nil ? "No leads yet" : "No matching leads",
                        message: viewModel.selectedStatus == nil
                            ? "New customer inquiries will appear here as they arrive."
                            : "No leads currently have this status.",
                        symbolName: "person.crop.circle.badge.questionmark"
                    )
                } else {
                    list(leads)
                }
            }
        }
        .navigationTitle("Leads & Inquiries")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                statusFilterMenu
            }
        }
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
        .onAppear { authService.recordActivity() }
    }

    private var statusFilterMenu: some View {
        Menu {
            Picker("Filter by status", selection: $viewModel.selectedStatus) {
                Text("All Statuses").tag(LeadStatus?.none)
                ForEach(LeadStatus.allCases) { status in
                    Label(status.rawValue, systemImage: status.symbolName)
                        .tag(LeadStatus?.some(status))
                }
            }
        } label: {
            Image(systemName: viewModel.selectedStatus == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter leads by status")
        .accessibilityValue(viewModel.selectedStatus?.rawValue ?? "All statuses")
    }

    private func list(_ leads: [Lead]) -> some View {
        List {
            Section {
                ForEach(leads) { lead in
                    LeadRowView(lead: lead)
                }
            } header: {
                Text("\(leads.count) inquir\(leads.count == 1 ? "y" : "ies")")
            }
        }
        .listStyle(.insetGrouped)
    }
}

// MARK: - Row

struct LeadRowView: View {
    let lead: Lead

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            details
            actions
        }
        .padding(.vertical, 6)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lead.customerName)
                    .font(.headline)
                Label(lead.serviceType.rawValue, systemImage: lead.serviceType.symbolName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            StatusBadge(
                text: lead.status.rawValue,
                symbolName: lead.status.symbolName,
                tint: lead.status.tint
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(lead.customerName). \(lead.serviceType.rawValue) inquiry. Status: \(lead.status.rawValue)."
        )
    }

    private var details: some View {
        // `Grid` with fixed captions was replaced by rows that reflow, so large
        // Dynamic Type sizes do not truncate the values.
        VStack(alignment: .leading, spacing: 6) {
            detailRow("Destination", value: lead.destination, symbol: "mappin.and.ellipse")
            detailRow("Travel dates", value: lead.travelDates, symbol: "calendar")
            detailRow("Party size",
                      value: "\(lead.paxCount) traveller\(lead.paxCount == 1 ? "" : "s")",
                      symbol: "person.2.fill")
            detailRow("Est. budget",
                      value: Formatters.currency(lead.estimatedBudget, code: lead.currencyCode),
                      symbol: "dollarsign.circle",
                      valueColor: .green)
        }
    }

    private func detailRow(
        _ label: String,
        value: String,
        symbol: String,
        valueColor: Color = .primary
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Label(label, systemImage: symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Text(value)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(valueColor)
                    .multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                Label(label, systemImage: symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(valueColor)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    private var actions: some View {
        HStack(spacing: 12) {
            // The audited call button did `URL(string: "tel:\(lead.phone)")` with
            // a formatted number containing spaces and parentheses, so the URL was
            // nil and the button silently did nothing. `dialableNumber` strips it.
            if let number = lead.dialableNumber,
               let url = URL(string: "tel:\(number)") {
                actionButton("Call", symbol: "phone.fill", tint: .green) {
                    UIApplication.shared.open(url)
                }
                .accessibilityLabel("Call \(lead.customerName)")
            }

            if let url = URL(string: "mailto:\(lead.email)") {
                actionButton("Email", symbol: "envelope.fill", tint: .blue) {
                    UIApplication.shared.open(url)
                }
                .accessibilityLabel("Email \(lead.customerName)")
            }
        }
        // Buttons inside a List row otherwise steal the whole-row tap.
        .buttonStyle(.borderless)
    }

    private func actionButton(
        _ title: String,
        symbol: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.caption)
                .fontWeight(.bold)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)   // 44pt minimum. (Audit §9.)
                .background(tint, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(.white)
        }
    }
}

// MARK: - View model

@MainActor
final class LeadsListViewModel: ObservableObject {

    @Published private(set) var state: LoadState<[Lead]> = .idle
    @Published var selectedStatus: LeadStatus? {
        didSet { Task { await load() } }
    }

    private let repository: AdminRepository

    init(repository: AdminRepository? = nil) {
        self.repository = repository ?? RepositoryFactory.make()
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let page = try await repository.fetchLeads(
                page: 1, pageSize: 50, status: selectedStatus
            )
            state = .loaded(page.items)
        } catch let error as APIError {
            state = .failed(error.localizedDescription, isRetryable: error.isRetryable)
        } catch {
            state = .failed(error.localizedDescription, isRetryable: true)
        }
    }
}
