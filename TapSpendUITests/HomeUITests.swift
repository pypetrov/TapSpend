import XCTest

/// Requirements 27.3, 27.5 and 27.6 on screen, over the `insights` seed (see `InsightsFixture`): EUR 80.00 this month
/// (Groceries 42.50, Food 20.00, Transport 10.00, Uncategorized 7.50), USD 25.00 (Entertainment), nothing last month.
final class HomeUITests: TapSpendUITestCase {
    @MainActor
    func testHomeComparesThisMonthWithLastMonthAndListsTopCategoriesAndRecentPayments() {
        let app = launchInsights()
        waitForLabel("home.summary.EUR", containing: ["This month", "80.00", "€80.00 more than last month", "Last month: €0.00"], in: app)
        waitForLabel("home.summary.USD", containing: ["25.00", "$25.00 more than last month"], in: app)
        waitForLabel("home.category.EUR.groceries", containing: ["Groceries", "42.50"], in: app)
        XCTAssertTrue(element("home.category.EUR.food", in: app).exists, "The second category is missing")
        XCTAssertTrue(element("home.category.EUR.transport", in: app).exists, "The third category is missing")
        XCTAssertFalse(element("home.category.EUR.uncategorized", in: app).exists, "Home lists more than three categories")
        let recent = element("home.recent", in: app)
        app.scrollToElement(recent, in: app.scrollViews.firstMatch)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home.recent.' AND identifier != 'home.recent'"))
        XCTAssertEqual(rows.count, 5, "Home does not list the five newest payments")
    }

    /// "See all" opens the Activity tab, and the pending banner still opens the Pending Inbox from Home.
    @MainActor
    func testSeeAllOpensActivityAndThePendingBannerOpensTheInbox() {
        let app = launchInsights()
        let banner = app.buttons["overview.pending"]
        XCTAssertTrue(banner.waitForExistence(timeout: 15), "Home shows no pending banner")
        banner.tap()
        XCTAssertTrue(element("pending.list", in: app).waitForExistence(timeout: 10), "The Pending Inbox did not open")
        app.buttons["BackButton"].tap()
        let seeAll = app.buttons["home.seeAll"]
        app.scrollToElement(seeAll, in: app.scrollViews.firstMatch)
        seeAll.tap()
        XCTAssertTrue(app.tabBars.buttons["Activity"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("activity.list", in: app).waitForExistence(timeout: 10), "See all did not open Activity")
        XCTAssertTrue(app.tabBars.buttons["Activity"].isSelected)
    }

    @MainActor
    func testHomeBeforeAnyPaymentExplainsHowPaymentsAppear() {
        let app = launchApp(completedOnboardingSteps: 5)
        XCTAssertTrue(element("home.empty", in: app).waitForExistence(timeout: 15), "Home shows no empty state")
        XCTAssertTrue(app.buttons["shell.add"].exists)
    }
}
