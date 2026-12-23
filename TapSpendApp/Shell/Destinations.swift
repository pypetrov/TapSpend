import ExpenseCore
import SwiftUI

/// The Overview shows how many payments are waiting, with a banner that opens the Pending Inbox. The full Home screen is built in later
/// tasks; the pending count follows the store, and the automation banner follows the recorded captures.
struct OverviewView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var pending: PendingOverviewModel
    /// The period, card and category filters. Its `query` is what the totals, charts and list read.
    @State private var filter: OverviewFilterModel
    /// The per-currency totals and breakdowns for the filter's query.
    @State private var insights: InsightsModel
    /// The automation state behind the one banner about the automation (reminder or empty-capture warning).
    @State private var automation: AutomationSetupModel
    @State private var guide: AutomationGuideModel
    @State private var isInboxPresented = false

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _pending = State(initialValue: PendingOverviewModel(store: LivePendingStore(dependencies: dependencies)))
        let filter = OverviewFilterModel(
            store: CatalogFilterOptions(dependencies: dependencies), newRangeDates: UITestLaunch.newCustomRangeDates
        )
        _filter = State(initialValue: filter)
        _insights = State(initialValue: InsightsModel(store: LiveInsightsStore(dependencies: dependencies), calendar: filter.calendar))
        _automation = State(initialValue: AutomationSetupModel(preferences: dependencies.preferences))
        _guide = State(initialValue: AutomationGuideModel(launcher: dependencies.shortcuts))
    }

    var body: some View {
        // Scrolls from the top, so the reminder sits under the title and large text cannot
        // push content over it.
        ScrollView {
            VStack(spacing: 12) {
                switch automation.banner {
                case .setupReminder: SetupReminderBanner(onOpen: automation.openGuide)
                case .emptyCaptureWarning: EmptyCaptureWarningBanner(onFix: automation.openGuide)
                case nil: EmptyView()
                }
                SigningExpiryBanner(model: session.signing)
                OverviewFilterBar(model: filter)
                if pending.count > 0 {
                    PendingBannerView(count: pending.count) { isInboxPresented = true }
                }
                InsightsView(model: insights) { route in
                    Task { await session.router.open(route) }
                }
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        // A real container, so the reminder and pending identifiers inside are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview")
        // The count follows the store itself, so a payment captured while Home is open shows at once.
        .task { await pending.observe() }
        // The card and category options follow the store the same way.
        .task { await filter.observe() }
        // The period moves on at midnight and at a month or year change, and after time away (requirement 14.13
        // starts a launch on This month; a filter the user chose is kept when the app returns).
        .task { await filter.followClock(notificationSignals(named: UIApplication.significantTimeChangeNotification)) }
        .task(id: session.activationCount) { filter.refreshPeriod() }
        // The totals follow the filters and the store: a new query restarts the load and its observation.
        .task(id: filter.query) { await insights.observe(query: filter.query) }
        // Pushed from a flag, not from the banner, so the Inbox stays open (showing its empty state)
        // when the last payment is filed and the banner goes away.
        .navigationDestination(isPresented: $isInboxPresented) {
            PendingInboxScreen(model: pending) { route in
                Task { await session.router.open(route) }
            }
        }
        // A capture through the App Intent updates the automation banner at once.
        .task { await automation.observe() }
        .sheet(isPresented: $automation.isGuidePresented) {
            NavigationStack {
                AutomationGuideScreen(model: guide)
                    .toolbar { Button("Close") { automation.isGuidePresented = false } }
            }
        }
    }
}

/// Settings so far: Categories, Quick categories, Cards, Currency, the Automation Guide and the latest automated capture. The remaining
/// settings are added by later tasks.
struct SettingsPlaceholderView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @Environment(\.dismiss) private var dismiss
    @State private var guide: AutomationGuideModel
    @State private var setup: AutomationSetupState

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _guide = State(initialValue: AutomationGuideModel(launcher: dependencies.shortcuts))
        _setup = State(initialValue: dependencies.preferences.automationSetup)
    }

    var body: some View {
        NavigationStack {
            List {
                if let categories = dependencies.categories {
                    NavigationLink("category.list.title") {
                        CategoryListScreen(store: categories)
                    }
                    .accessibilityIdentifier("settings.categories")
                }
                if let quickSets = dependencies.quickSets {
                    NavigationLink("quickSet.overview.title") {
                        QuickSetOverviewScreen(store: quickSets)
                    }
                    .accessibilityIdentifier("settings.quickCategories")
                }
                if let cards = dependencies.cards {
                    NavigationLink("card.list.title") {
                        CardListScreen(
                            store: cards, quickSets: dependencies.quickSets,
                            coordinator: dependencies.destructive, onChange: { session.dataDidChange() })
                    }
                    .accessibilityIdentifier("settings.cards")
                }
                NavigationLink("currency.title") {
                    CurrencySettingsScreen(preferences: dependencies.preferences)
                }
                .accessibilityIdentifier("settings.currency")
                Section("automation.settings.section") {
                    NavigationLink("automation.guide.title") {
                        AutomationGuideScreen(model: guide)
                    }
                    .accessibilityIdentifier("settings.automationGuide")
                    LastCaptureRow(setup: setup)
                }
                if let coordinator = dependencies.destructive, let cards = dependencies.cards {
                    Section("settings.data.section") {
                        NavigationLink("data.title") {
                            DataManagementScreen(
                                dependencies: dependencies, coordinator: coordinator, cards: cards,
                                onChange: { session.dataDidChange() })
                        }
                        .accessibilityIdentifier("settings.data")
                    }
                }
                SigningInfoRow(model: session.signing)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() } }
            .task(id: session.refreshToken) { setup = dependencies.preferences.automationSetup }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("destination.settings")
    }
}
