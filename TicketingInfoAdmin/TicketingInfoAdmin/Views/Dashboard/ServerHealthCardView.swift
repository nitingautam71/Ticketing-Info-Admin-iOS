import SwiftUI

public struct ServerHealthCardView: View {

    public let metrics: DashboardMetrics

    public init(metrics: DashboardMetrics) {
        self.metrics = metrics
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            Divider()

            // `AdaptiveStack` wraps to vertical at large Dynamic Type sizes. The
            // audited card used a fixed 3-column HStack, which clipped or
            // truncated badly for anyone using larger text. (Audit §9.)
            gauges
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private var header: some View {
        HStack {
            Text("Server & Website Health")
                .font(.headline)

            Spacer()

            // The audited header hardcoded a green circle and a green badge
            // regardless of `websiteStatus`, so an offline site still rendered
            // green. Status now drives both icon and colour.
            StatusBadge(
                text: metrics.websiteStatus.rawValue,
                symbolName: metrics.websiteStatus.symbolName,
                tint: metrics.websiteStatus.tint
            )
        }
    }

    @ViewBuilder
    private var gauges: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) {
                gaugeViews
            }
            VStack(alignment: .leading, spacing: 16) {
                gaugeViews
            }
        }
    }

    @ViewBuilder
    private var gaugeViews: some View {
        gauge(
            label: "CPU Load",
            value: metrics.serverCPUUsage,
            tint: metrics.serverCPUUsage > 80 ? .red : .orange,
            format: 1
        )
        gauge(
            label: "Memory Usage",
            value: metrics.serverMemoryUsage,
            tint: metrics.serverMemoryUsage > 85 ? .red : .blue,
            format: 1
        )
        gauge(
            label: "Uptime",
            value: metrics.serverUptimePercentage,
            tint: .green,
            format: 2
        )
    }

    private func gauge(label: String, value: Double, tint: Color, format: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)

            ProgressView(value: min(max(value, 0), 100), total: 100)
                .tint(tint)

            Text(Formatters.percent(value, fractionDigits: format))
                .font(.footnote)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Formatters.percent(value, fractionDigits: format))
    }
}
