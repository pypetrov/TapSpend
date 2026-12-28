import XCTest

/// One way of looking at the app that the screenshot tour captures: an appearance and a text size.
/// The name starts every screenshot's file name, so CI exports them as `<name>_<screen>.png`.
struct ScreenshotConfiguration {
    let name: String
    let appearance: XCUIDevice.Appearance
    /// A `UIContentSizeCategory` raw value, or nil for the system default size.
    let contentSizeCategory: String?

    /// Light mode at the default text size.
    static let lightDefaultSize = ScreenshotConfiguration(
        name: "light-default", appearance: .light, contentSizeCategory: nil
    )
    /// Dark mode at the second-largest accessibility text size.
    static let darkAccessibilityXL = ScreenshotConfiguration(
        name: "dark-axl", appearance: .dark, contentSizeCategory: "UICTContentSizeCategoryAccessibilityXL"
    )
    /// Light mode at the largest accessibility text size (AX5), for the text hierarchy check (requirement 37.14).
    static let lightAccessibilityAX5 = ScreenshotConfiguration(
        name: "light-ax5", appearance: .light, contentSizeCategory: "UICTContentSizeCategoryAccessibilityXXXL"
    )

    /// Launch arguments that set the appearance and text size for the app under test. The
    /// appearance is also forced in the app, because the simulator-wide setting did not reach the
    /// app in CI (the dark screenshots came out light).
    var launchArguments: [String] {
        let scheme = appearance == .dark ? "dark" : "light"
        let textSize = contentSizeCategory.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? []
        return ["-tapspend.uiTest.colorScheme", scheme] + textSize
    }
}

extension TapSpendUITestCase {
    /// Switches the simulator to the configuration's appearance and restores light mode when the
    /// test ends, so later tests do not inherit dark mode. Call once, before launching the app.
    @MainActor
    func apply(_ configuration: ScreenshotConfiguration) {
        XCUIDevice.shared.appearance = configuration.appearance
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = .light }
    }

    /// Attaches a screenshot of the whole screen, kept even when the test passes. The attachment
    /// is named `<configuration>_<screen>` so the exported file has a stable, readable name.
    @MainActor
    func captureScreen(_ screen: String, in configuration: ScreenshotConfiguration) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(configuration.name)_\(screen)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
