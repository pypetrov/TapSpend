import ExpenseCore
import SwiftUI

/// Settings so far: Categories, Quick categories, Cards, Currency, the Automation Guide and the latest automated capture. The remaining
/// settings are added by later tasks.
struct SettingsPlaceholderView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var guide: AutomationGuideModel
    @State private var setup: AutomationSetupState
    #if DEBUG
    @State private var isStoringDemoData = false
    #endif
    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _guide = State(initialValue: AutomationGuideModel(launcher: dependencies.shortcuts))
        _setup = State(initialValue: dependencies.preferences.automationSetup)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("settings.spending.section") {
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
                }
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
                #if DEBUG
                // Debug builds only: a phone cannot pass launch arguments, so this stores the demo data for the
                // smooth-scrolling check. Settings > Data management removes it again.
                Section("Developer") {
                    Button(isStoringDemoData ? "Storing…" : "Store 1,000 demo payments") {
                        isStoringDemoData = true
                        Task {
                            try? await DemoData.storeLongHistory(in: dependencies)
                            session.dataDidChange()
                            isStoringDemoData = false
                        }
                    }
                    .disabled(isStoringDemoData)
                    .accessibilityIdentifier("settings.demoData")
                }
                #endif
                Section("settings.about.section") {
                    SigningInfoRow(model: session.signing)
                    LabeledContent("settings.version", value: Self.versionText)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("settings.version")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: session.refreshToken) { setup = dependencies.preferences.automationSetup }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("destination.settings")
    }

    /// The app's version and build, such as "1.0 (12)".
    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
