import Foundation

/// What the app knows about the Wallet automation. TapSpend cannot see the user's Shortcuts, so the
/// only evidence that the automation works is a payment that arrived through it (design: setup
/// reminder "disappears only after the first automated capture timestamp is recorded").
public struct AutomationSetupState: Equatable, Sendable {
    /// When the most recent automated capture was received, or nil if there has never been one.
    public let lastCapture: Date?

    public init(lastCapture: Date?) {
        self.lastCapture = lastCapture
    }

    /// True until the first automated capture; Home shows the setup reminder meanwhile (5.4).
    public var needsSetupReminder: Bool { lastCapture == nil }

    /// The date and time of the latest automated capture for Settings (5.5), or nil if there is none.
    /// Medium date and short time in the given locale and time zone.
    public func lastCaptureText(locale: Locale = .current, timeZone: TimeZone = .current) -> String? {
        guard let lastCapture else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: lastCapture)
    }
}
