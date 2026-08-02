import Foundation

/// Locale-aware formatting.
///
/// Replaces `String(format: "$%.2f", value)`, which appeared in four separate
/// views. That hardcoded a dollar sign, US digit grouping, and a two-decimal
/// convention, and would misreport any non-USD amount. It also fed a `Double`
/// through a `%f` conversion for money. (Audit M-10.)
///
/// It also replaces the `DateFormatter` that the audited `refreshLiveTelemetry`
/// allocated fresh on every call — a notoriously expensive object, constructed
/// every five seconds for the lifetime of the process.
public enum Formatters {

    // MARK: Currency

    public static func currency(_ amount: Decimal, code: String) -> String {
        amount.formatted(.currency(code: code).precision(.fractionLength(2)))
    }

    /// Abbreviated form for metric cards, where horizontal space is tight.
    /// `56490` becomes `$56.5K`.
    public static func compactCurrency(_ amount: Decimal, code: String) -> String {
        let magnitude = abs(NSDecimalNumber(decimal: amount).doubleValue)
        guard magnitude >= 10_000 else {
            return amount.formatted(.currency(code: code).precision(.fractionLength(0)))
        }
        return magnitude.formatted(
            .currency(code: code).notation(.compactName).precision(.fractionLength(1))
        )
    }

    // MARK: Numbers

    public static func decimal(_ value: Int) -> String {
        value.formatted(.number)
    }

    public static func percent(_ value: Double, fractionDigits: Int = 1) -> String {
        (value / 100).formatted(
            .percent.precision(.fractionLength(fractionDigits))
        )
    }

    // MARK: Dates

    public static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .standard)
    }

    public static func shortDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    public static func relative(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named))
    }

    // MARK: Durations

    /// `142` becomes `2m 22s`. Used for time-on-page, which the audited UI
    /// rendered as a raw `"\(seconds)s on page"` — unreadable past a minute or
    /// two, and meaningless to VoiceOver.
    public static func duration(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60

        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m \(secs)s" }
        return "\(secs)s"
    }

    /// Spelled-out variant for accessibility labels, where "2m 22s" is read badly.
    public static func spokenDuration(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let minutes = clamped / 60
        let secs = clamped % 60

        switch (minutes, secs) {
        case (0, let s):
            return "\(s) second\(s == 1 ? "" : "s")"
        case (let m, 0):
            return "\(m) minute\(m == 1 ? "" : "s")"
        case (let m, let s):
            return "\(m) minute\(m == 1 ? "" : "s") \(s) second\(s == 1 ? "" : "s")"
        }
    }
}
