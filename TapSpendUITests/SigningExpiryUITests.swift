import XCTest

/// Requirements 19.6 to 19.9 on screen: the reinstall reminder on Home and the expiry row in Settings, for a
/// provisioning profile the app is given at launch (`-tapspend.uiTest.signingProfile`), because a Simulator
/// build has none. Each test is one launch that checks Settings and Home together, since a launch costs 20 to 40 s.
final class SigningExpiryUITests: TapSpendUITestCase {
    /// What a launch shows: the Settings row with the date, and the Home banner with the text it contains.
    private struct Expectation {
        /// Whether Settings shows the expiry date.
        let showsRow: Bool
        /// The text the banner contains, or nil when Home shows no banner.
        let bannerContains: [String]?
    }

    @MainActor
    func testMoreThanFortyEightHoursLeftShowsTheDateButNoReminder() {
        check(profile: "72", Expectation(showsRow: true, bannerContains: nil))
    }

    @MainActor
    func testThirtyHoursLeftShowsTheReminder() {
        check(profile: "30", Expectation(showsRow: true, bannerContains: ["Reinstall TapSpend soon", "30 hours"]))
    }

    @MainActor
    func testTwelveHoursLeftShowsTheReminder() {
        check(profile: "12", Expectation(showsRow: true, bannerContains: ["Reinstall TapSpend soon", "12 hours"]))
    }

    @MainActor
    func testAnExpiredProfileShowsTheExpiredReminderAndKeepsTheDate() {
        check(profile: "expired", Expectation(showsRow: true, bannerContains: ["TapSpend has expired"]))
    }

    /// The Simulator build as CI runs it, with no profile: neither view exists (requirement 19.9).
    @MainActor
    func testWithoutAProfileNoExpiryViewShows() {
        check(profile: nil, Expectation(showsRow: false, bannerContains: nil))
    }

    /// Launches with `profile` (none when nil), looks at Settings first, which also proves the profile was
    /// read before the banner is judged absent, then closes it and looks at Home.
    @MainActor
    private func check(profile: String?, _ expected: Expectation, file: StaticString = #filePath, line: UInt = #line) {
        let arguments = profile.map { ["-tapspend.uiTest.signingProfile", $0] } ?? []
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: arguments)
        XCTAssertTrue(app.buttons["shell.settings"].waitForExistence(timeout: 10), "Home is not shown", file: file, line: line)
        app.buttons["shell.settings"].tap()
        XCTAssertTrue(element("settings.cards", in: app).waitForExistence(timeout: 10), "Settings did not open", file: file, line: line)
        let row = element("settings.signingExpiry", in: app)
        if expected.showsRow {
            app.scrollToElement(row, in: app.collectionViews.firstMatch, file: file, line: line)
            XCTAssertTrue(row.label.contains("Installation expires"), "The row is \(row.label)", file: file, line: line)
            XCTAssertNotNil(row.label.range(of: #"\b20\d\d\b"#, options: .regularExpression), "The row shows no date: \(row.label)",
                            file: file, line: line)
        } else {
            XCTAssertFalse(row.exists, "Settings shows an expiry row", file: file, line: line)
        }
        app.buttons["Close"].tap()
        let banner = element("overview.signingReminder", in: app)
        guard let fragments = expected.bannerContains else {
            XCTAssertTrue(app.buttons["shell.settings"].waitForExistence(timeout: 10), "Home did not come back", file: file, line: line)
            XCTAssertFalse(banner.exists, "Home shows a reinstall reminder", file: file, line: line)
            return
        }
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "Home shows no reinstall reminder", file: file, line: line)
        for fragment in fragments {
            XCTAssertTrue(banner.label.contains(fragment), "The reminder says \(banner.label)", file: file, line: line)
        }
    }
}
