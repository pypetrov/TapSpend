import Foundation

/// Localized wording for the signing views. All text lives in `Localizable.xcstrings` (requirement 17.6).
struct SigningText: Sendable {
    var locale = Locale.current
    var timeZone = TimeZone.current

    /// The time left, rounded up to whole minutes, for example "47 hours, 59 minutes".
    func remaining(_ interval: TimeInterval) -> String {
        let minutes = (max(interval, 0) / 60).rounded(.up)
        return Duration.seconds(minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .wide, maximumUnitCount: 2).locale(locale)
        )
    }

    func reminderDetail(remaining interval: TimeInterval) -> String {
        String(format: String(localized: "signing.banner.remaining.format"), locale: locale, remaining(interval))
    }

    func expiryDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone))
    }

    /// Every catalog key this type and the signing notification read, for the catalog-completeness test.
    static let catalogKeys = [
        "signing.banner.title", "signing.banner.remaining.format", "signing.banner.expired",
        "signing.row.label", "signing.notification.title", "signing.notification.body",
    ]
}
