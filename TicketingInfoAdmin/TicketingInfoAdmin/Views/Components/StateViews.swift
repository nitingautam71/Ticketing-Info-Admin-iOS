import SwiftUI

/// Shared state presentation.
///
/// The audited app had no error state, no empty state and no retry affordance
/// anywhere — a failed WebView load showed a blank white screen, and an empty
/// list showed an empty list. (Audit §8, M-16.)

// MARK: - Error

public struct ErrorStateView: View {
    public let message: String
    public let isRetryable: Bool
    public let retryAction: (() async -> Void)?

    public init(message: String, isRetryable: Bool = true, retryAction: (() async -> Void)? = nil) {
        self.message = message
        self.isRetryable = isRetryable
        self.retryAction = retryAction
    }

    public var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            Text("Something went wrong")
                .font(.headline)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if isRetryable, let retryAction {
                Button {
                    Task { await retryAction() }
                } label: {
                    Label("Try Again", systemImage: "arrow.clockwise")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                // 44pt minimum touch target — several controls in the audited UI
                // were below it. (Audit §9.)
                .frame(minHeight: 44)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Error. \(message)")
    }
}

// MARK: - Empty

public struct EmptyStateView: View {
    public let title: String
    public let message: String
    public let symbolName: String

    public init(title: String, message: String, symbolName: String) {
        self.title = title
        self.message = message
        self.symbolName = symbolName
    }

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Loading

public struct LoadingStateView: View {
    public let message: String

    public init(message: String = "Loading…") {
        self.message = message
    }

    public var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
    }
}

// MARK: - Offline banner

public struct OfflineBanner: View {
    @ObservedObject private var monitor = NetworkMonitor.shared

    public init() {}

    public var body: some View {
        if monitor.hasDeterminedInitialState && !monitor.isConnected {
            HStack(spacing: 8) {
                Image(systemName: "wifi.slash")
                    .accessibilityHidden(true)
                Text("You're offline. Showing the last loaded data.")
                    .font(.footnote)
                    .fontWeight(.medium)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.orange.opacity(0.18))
            .foregroundStyle(.primary)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isStaticText)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Sample data banner

#if DEBUG
/// Unmissable marker that figures on screen are fixtures.
///
/// The audited build displayed `$56,490.00` revenue and 99.99% uptime as though
/// measured, with no indication they were literals. An operator could not tell.
/// (Audit C-4.)
public struct SampleDataBanner: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "testtube.2")
                .accessibilityHidden(true)
            Text("SAMPLE DATA — not live figures")
                .font(.caption)
                .fontWeight(.bold)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.purple.opacity(0.22))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Warning: this screen is showing sample data, not live figures.")
    }
}
#endif

// MARK: - Status badge

/// Badge carrying both an icon and text, so status never depends on colour alone
/// — WCAG 1.4.1. The audited badges were colour-only, and the bookings list
/// rendered every status in green regardless of value. (Audit §9.)
public struct StatusBadge: View {
    public let text: String
    public let symbolName: String
    public let tint: Color

    public init(text: String, symbolName: String, tint: Color) {
        self.text = text
        self.symbolName = symbolName
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbolName)
                .font(.caption2)
            Text(text)
                .font(.caption2)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.opacity(0.16), in: Capsule())
        .foregroundStyle(tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

// MARK: - Semantic colours

public extension BookingStatus {
    var tint: Color {
        switch self {
        case .pendingPayment: return .orange
        case .confirmed: return .green
        case .completed: return .blue
        case .cancelled: return .red
        case .refunded: return .purple
        }
    }
}

public extension LeadStatus {
    var tint: Color {
        switch self {
        case .new: return .blue
        case .contactAttempted: return .orange
        case .quoteSent: return .purple
        case .booked: return .green
        case .lost: return .secondary
        }
    }
}

public extension HealthStatus {
    var tint: Color {
        switch self {
        case .operational: return .green
        case .degraded: return .orange
        case .offline: return .red
        case .maintenance: return .blue
        }
    }
}
