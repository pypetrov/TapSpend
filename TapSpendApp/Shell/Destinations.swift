import ExpenseCore
import SwiftUI

/// The Overview shows how many payments are waiting. The full Home screen is built in later
/// tasks; this view already reloads on every data change and app activation.
struct OverviewView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var pendingCount: Int?
    @State private var setup: AutomationSetupState
    @State private var guide: AutomationGuideModel
    @State private var isGuidePresented = false

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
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
                Image(systemName: "creditcard")
                    .font(.system(size: 44))
                    .accessibilityHidden(true)
                Text("TapSpend")
                    .font(.largeTitle.bold())
                if let pendingCount, pendingCount > 0 {
                    Text("\(pendingCount) payments need a category")
                        .accessibilityIdentifier("overview.pending")
                }
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        // A real container, so the reminder and pending identifiers inside are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview")
        .task(id: session.refreshToken) {
            pendingCount = (try? await dependencies.repository.pending())?.count
            setup = dependencies.preferences.automationSetup
        }
        .sheet(isPresented: $isGuidePresented) {
            NavigationStack {
                AutomationGuideScreen(model: guide)
                    .toolbar { Button("Close") { isGuidePresented = false } }
            }
        }
    }
}

/// Stand-in until the manual entry form is built.
struct AddExpensePlaceholderView: View {
    let session: AppSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Add expense")
                .navigationTitle("Add expense")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { dismiss() } }
        }
        .accessibilityIdentifier("destination.add")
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

/// Stand-in until the category picker is built.
struct CategoryPickerPlaceholderView: View {
    let session: AppSession
    let expenseID: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Choose a category")
                .navigationTitle("Category")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { dismiss() } }
        }
        .accessibilityIdentifier("destination.categoryPicker")
    }
}
