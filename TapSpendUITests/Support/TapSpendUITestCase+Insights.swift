import XCTest

extension TapSpendUITestCase {
    /// Starts the app past onboarding with the Overview's insights data stored (see `InsightsFixture`).
    @MainActor
    func launchInsights(extraArguments: [String] = []) -> XCUIApplication {
        launchApp(completedOnboardingSteps: 5, extraArguments: ["-tapspend.uiTest.seed", "insights"] + extraArguments)
    }

    /// Waits until the element has every part in its label, and fails with what it says instead.
    @MainActor
    func waitForLabel(
        _ identifier: String, containing parts: [String], in app: XCUIApplication, timeout: TimeInterval = 15,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let target = element(identifier, in: app)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if target.exists, parts.allSatisfy({ target.label.contains($0) }) { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTFail("\(identifier) \(target.exists ? "reads \"\(target.label)\"" : "is not shown"), expected \(parts)", file: file, line: line)
    }
}
