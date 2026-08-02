import SwiftUI

public struct BookingsListView: View {

    @StateObject private var viewModel = BookingsListViewModel()
    @EnvironmentObject private var authService: AuthenticationService

    public init() {}

    public var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading:
                LoadingStateView(message: "Loading bookings…")

            case .failed(let message, let isRetryable):
                ScrollView {
                    ErrorStateView(
                        message: message,
                        isRetryable: isRetryable,
                        retryAction: { await viewModel.load() }
                    )
                }

            case .loaded(let bookings):
                if bookings.isEmpty {
                    EmptyStateView(
                        title: viewModel.selectedStatus == nil ? "No bookings yet" : "No matching bookings",
                        message: viewModel.selectedStatus == nil
                            ? "Confirmed bookings will appear here."
                            : "No bookings currently have this status.",
                        symbolName: "ticket"
                    )
                } else {
                    list(bookings)
                }
            }
        }
        .navigationTitle("Bookings")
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
                Text("All Statuses").tag(BookingStatus?.none)
                ForEach(BookingStatus.allCases, id: \.self) { status in
                    Label(status.rawValue, systemImage: status.symbolName)
                        .tag(BookingStatus?.some(status))
                }
            }
        } label: {
            Image(systemName: viewModel.selectedStatus == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter bookings by status")
        .accessibilityValue(viewModel.selectedStatus?.rawValue ?? "All statuses")
    }

    private func list(_ bookings: [Booking]) -> some View {
        List {
            Section {
                ForEach(bookings) { booking in
                    BookingRowView(booking: booking)
                }
            } header: {
                Text("\(bookings.count) booking\(bookings.count == 1 ? "" : "s")")
            }
        }
        .listStyle(.insetGrouped)
    }
}

// MARK: - Row

struct BookingRowView: View {
    let booking: Booking

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PNR \(booking.pnr)")
                        .font(.subheadline)
                        .fontDesign(.monospaced)
                        .foregroundStyle(.orange)
                    Text(booking.customerName)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                }

                Spacer(minLength: 8)

                // The audited row hardcoded `.background(Color.green.opacity(0.15))`
                // and `.foregroundColor(.green)` for every booking, so a cancelled
                // booking was visually identical to a confirmed one. (Audit §9.)
                StatusBadge(
                    text: booking.status.rawValue,
                    symbolName: booking.status.symbolName,
                    tint: booking.status.tint
                )
            }

            Divider()

            ViewThatFits(in: .horizontal) {
                HStack {
                    routeLabel
                    Spacer(minLength: 12)
                    amountLabel
                }
                VStack(alignment: .leading, spacing: 6) {
                    routeLabel
                    amountLabel
                }
            }

            Text("Departs \(Formatters.shortDate(booking.departureDate))")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            """
            Booking \(booking.pnr) for \(booking.customerName). \
            \(booking.origin) to \(booking.destination). \
            \(Formatters.currency(booking.totalAmount, code: booking.currencyCode)). \
            Departing \(Formatters.shortDate(booking.departureDate)). \
            Status: \(booking.status.rawValue).
            """
        )
    }

    private var routeLabel: some View {
        Label(
            "\(booking.origin) → \(booking.destination)",
            systemImage: booking.serviceType.symbolName
        )
        .font(.caption)
        .fontWeight(.medium)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var amountLabel: some View {
        Text(Formatters.currency(booking.totalAmount, code: booking.currencyCode))
            .font(.subheadline)
            .fontWeight(.bold)
            .foregroundStyle(.green)
            .monospacedDigit()
    }
}

// MARK: - View model

@MainActor
final class BookingsListViewModel: ObservableObject {

    @Published private(set) var state: LoadState<[Booking]> = .idle
    @Published var selectedStatus: BookingStatus? {
        didSet { Task { await load() } }
    }

    private let repository: AdminRepository

    init(repository: AdminRepository? = nil) {
        self.repository = repository ?? RepositoryFactory.make()
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let page = try await repository.fetchBookings(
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
