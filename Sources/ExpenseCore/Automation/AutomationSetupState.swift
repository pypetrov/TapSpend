import Foundation

/// What the app knows about the Wallet automation. TapSpend cannot see the user's Shortcuts, so the
/// only evidence that the automation works is a payment that arrived through it (design: setup
/// reminder "disappears only after the first automated capture timestamp is recorded").
public struct AutomationSetupState: Equatable, Sendable {
    /// When the most recent automated capture was received, or nil if there has never been one.
    public let lastCapture: Date?

    /// Whether that capture delivered no amount, merchant or card name (requirement 23.2).
    public let lastCaptureWasEmpty: Bool

    public init(lastCapture: Date?, lastCaptureWasEmpty: Bool = false) {
        self.lastCapture = lastCapture
        self.lastCaptureWasEmpty = lastCaptureWasEmpty
    }

    /// True until the first automated capture; Home shows the setup reminder meanwhile (5.4).
    public var needsSetupReminder: Bool { lastCapture == nil }

    /// True exactly while the latest automated capture was an Empty_Capture. A later capture with
    /// any field clears it, and without a capture there is nothing to warn about (23.3, 23.5).
    public var showsEmptyCaptureWarning: Bool { lastCapture != nil && lastCaptureWasEmpty }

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
