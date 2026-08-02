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
        let value = NSDecimalNumber(decimal: amount).doubleValue
        let magnitude = abs(value)

        guard magnitude >= 10_000 else {
            return amount.formatted(.currency(code: code).precision(.fractionLength(0)))
        }

        // Scaled by hand rather than with `.notation(.compactName)`.
        //
        // That modifier does not exist on the currency format styles — it is
        // declared on the plain `FloatingPointFormatStyle`/`IntegerFormatStyle`
        // number styles only. The previous expression did not compile, which is
        // one of the errors that surfaced the first time this project was ever
        // built.
        //
        // The scaled amount is still formatted through `.currency`, so the
        // symbol and its placement continue to come from the locale rather than
        // being hardcoded. The magnitude suffix is appended in English, which is
        // correct for this internal US-operator tool but is a localisation gap
        // if that ever changes.
        let divisor: Double
        let suffix: String

        switch magnitude {
        case 1_000_000_000...:
            divisor = 1_000_000_000
            suffix = "B"
        case 1_000_000...:
            divisor = 1_000_000
            suffix = "M"
        default:
            divisor = 1_000
            suffix = "K"
        }

        // Divides `value`, not `magnitude`, so negative amounts keep their sign.
        let scaled = Decimal(value / divisor)
        let formatted = scaled.formatted(
            .currency(code: code).precision(.fractionLength(1))
        )
        return formatted + suffix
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
