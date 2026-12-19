import ExpenseCore
import SwiftUI

/// The Overview shows how many payments are waiting, with a banner that opens the Pending Inbox. The full Home screen is built in later
/// tasks; the pending count follows the store, and the setup state reloads on every data change and app activation.
struct OverviewView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var pending: PendingOverviewModel
    /// The period, card and category filters. Its `query` is what the totals, charts and list read.
    @State private var filter: OverviewFilterModel
    @State private var setup: AutomationSetupState
    @State private var guide: AutomationGuideModel
    @State private var isGuidePresented = false
    @State private var isInboxPresented = false

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _pending = State(initialValue: PendingOverviewModel(store: LivePendingStore(dependencies: dependencies)))
        _filter = State(initialValue: OverviewFilterModel(
            store: CatalogFilterOptions(dependencies: dependencies), newRangeDates: UITestLaunch.newCustomRangeDates
        ))
        _setup = State(initialValue: dependencies.preferences.automationSetup)
        _guide = State(initialValue: AutomationGuideModel(launcher: dependencies.shortcuts))
    }

    var body: some View {
        // Scrolls from the top, so the reminder sits under the title and large text cannot
        // push content over it.
        ScrollView {
            VStack(spacing: 12) {
                if setup.needsSetupReminder {
                    SetupReminderBanner { isGuidePresented = true }
                }
                OverviewFilterBar(model: filter)
                Image(systemName: "creditcard")
                    .font(.system(size: 44))
                    .accessibilityHidden(true)
                Text("TapSpend")
                    .font(.largeTitle.bold())
                if pending.count > 0 {
                    PendingBannerView(count: pending.count) { isInboxPresented = true }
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
        // Pushed from a flag, not from the banner, so the Inbox stays open (showing its empty state)
        // when the last payment is filed and the banner goes away.
        .navigationDestination(isPresented: $isInboxPresented) {
            PendingInboxScreen(model: pending) { route in
                Task { await session.router.open(route) }
            }
        }
        .task(id: session.refreshToken) { setup = dependencies.preferences.automationSetup }
        .sheet(isPresented: $isGuidePresented) {
            NavigationStack {
                AutomationGuideScreen(model: guide)
                    .toolbar { Button("Close") { isGuidePresented = false } }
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
                        CardListScreen(store: cards, quickSets: dependencies.quickSets)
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
