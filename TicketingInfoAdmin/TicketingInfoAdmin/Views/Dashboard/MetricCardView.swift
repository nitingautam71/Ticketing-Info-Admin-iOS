import SwiftUI

public struct MetricCardView: View {

    public let title: String
    public let value: String
    public let subtitle: String
    public let iconName: String
    public let accentColor: Color
    /// Spoken form when the displayed value is abbreviated — "$56.5K" reads badly.
    public let accessibilityValue: String?

    /// `trendPercentage` has been removed.
    ///
    /// The audited dashboard passed hardcoded literals — `12.4`, `8.7`, `15.2`,
    /// `5.1` — straight into this view as trend indicators. They never changed and
    /// corresponded to nothing. A green "↗ 12.4%" beside a revenue figure is a
    /// specific factual claim about the business, and it was invented. Reinstate
    /// only when the API supplies a real period-over-period comparison. (Audit §8.)
    public init(
        title: String,
        value: String,
        subtitle: String,
        iconName: String,
        accentColor: Color,
        accessibilityValue: String? = nil
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.iconName = iconName
        self.accentColor = accentColor
        self.accessibilityValue = accessibilityValue
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.15))
                    .frame(width: 40, height: 40)
                Image(systemName: iconName)
                    .font(.headline)
                    .foregroundStyle(accentColor)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    // `.title2` scales with Dynamic Type. The audited card used a
                    // fixed `.system(size: 26)`, which does not scale at all and
                    // left low-vision users with unreadable metrics. (Audit §9.)
                    .font(.title2)
                    .fontWeight(.bold)
                    .fontDesign(.rounded)
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(accessibilityValue ?? value). \(subtitle)")
    }
}
