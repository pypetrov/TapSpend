import ExpenseCore
import SwiftUI

/// The Home tab: what needs attention first (the setup reminder or empty-capture warning, the reinstall
/// reminder, the pending banner), then This month against Last month, the top categories and the newest
/// payments (requirements 27.3 to 27.6). It is a short `ScrollView`; the full list is the Activity tab.
struct HomeScreen: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var model: HomeModel
    @State private var pending: PendingOverviewModel
    /// The automation state behind the one banner about the automation (reminder or empty-capture warning).
    @State private var automation: AutomationSetupModel
    @State private var guide: AutomationGuideModel
    @State private var isInboxPresented = false

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _model = State(initialValue: HomeModel(store: LiveHomeStore(dependencies: dependencies)))
        _pending = State(initialValue: PendingOverviewModel(store: LivePendingStore(dependencies: dependencies)))
        _automation = State(initialValue: AutomationSetupModel(preferences: dependencies.preferences))
        _guide = State(initialValue: AutomationGuideModel(launcher: dependencies.shortcuts))
    }

    var body: some View {
        NavigationStack {
            // Scrolls from the top, so the reminder sits under the title and large text cannot push content over it.
            ScrollView {
                VStack(spacing: 16) {
                    banners
                    content
                }
                .padding()
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("home.title")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add expense", systemImage: "plus") { Task { await session.router.open(.addExpense) } }
                        .accessibilityIdentifier("shell.add")
                }
            }
            // A real container, so the reminder and pending identifiers inside are kept.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("overview")
            // The count follows the store itself, so a payment captured while Home is open shows at once.
            .task { await pending.observe() }
            // The figures follow the store, and start again when the app returns, so a new month is picked up.
            .task(id: session.activationCount) { await model.observe() }
            // A capture through the App Intent updates the automation banner at once.
            .task { await automation.observe() }
            // Pushed from a flag, not from the banner, so the Inbox stays open (showing its empty state)
            // when the last payment is filed and the banner goes away.
            .navigationDestination(isPresented: $isInboxPresented) {
                PendingInboxScreen(model: pending) { route in Task { await session.router.open(route) } }
            }
            .sheet(isPresented: $automation.isGuidePresented) {
                NavigationStack {
                    AutomationGuideScreen(model: guide)
                        .toolbar { Button("Close") { automation.isGuidePresented = false } }
                }
            }
        }
    }

    @ViewBuilder
    private var banners: some View {
        switch automation.banner {
        case .setupReminder: SetupReminderBanner(onOpen: automation.openGuide)
        case .emptyCaptureWarning: EmptyCaptureWarningBanner(onFix: automation.openGuide)
        case nil: EmptyView()
        }
        SigningExpiryBanner(model: session.signing)
        if pending.count > 0 {
            PendingBannerView(count: pending.count) { isInboxPresented = true }
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.hasLoaded && model.summaries.isEmpty && model.recent.isEmpty {
            ContentUnavailableView {
                Label("home.empty.title", systemImage: "creditcard")
            } description: {
                Text("home.empty.description")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.empty")
        } else {
            ForEach(model.summaries) { summary in
                SummaryCard(summary: summary) { focus in Task { await session.router.open(.activity(focus)) } }
            }
            if !model.recent.isEmpty { recentPayments }
        }
    }

    /// The newest payments and the link to the whole list (requirement 27.6).
    private var recentPayments: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("home.recent.title")
            ForEach(model.recent) { row in
                if row.id != model.recent.first?.id { Divider() }
                Button { Task { await session.router.open(row.route) } } label: { HistoryRowView(row: row) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.recent.\(row.id.uuidString)")
            }
            Button { Task { await session.router.open(.tab(.activity)) } } label: {
                Text("home.seeAll").textRole(.link)
            }
            .padding(.top, 4)
                .accessibilityIdentifier("home.seeAll")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.recent")
    }
}

/// One currency: this month's total, the change from last month and the top categories.
private struct SummaryCard: View {
    let summary: HomeSummary
    /// Opens the payments behind the summary or a top category on the Activity tab (requirements 34.6 and 34.7).
    let onFocus: (ActivityFocus) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { onFocus(.homeMonth()) } label: { totals }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.summary.\(summary.id)")
            if !summary.categoryRows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("home.categories.title")
                    ForEach(summary.categoryRows) { row in
                        let identifier = "home.category.\(summary.id).\(row.id)"
                        Button { onFocus(row.focus?.onHome ?? .homeMonth()) } label: {
                            HomeCategoryRow(row: row, identifier: identifier).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(identifier)
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.section.\(summary.id)")
    }

    /// The Eyebrow, this month's Hero_Amount, the Change_Badge and last month's figure, read as one element (37.5).
    private var totals: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(verbatim: summary.currency.rawValue)
                Text(verbatim: "·").accessibilityHidden(true)
                Text("home.thisMonth.title")
            }
            .textRole(.eyebrow)
            AmountText(text: summary.thisMonthText, role: .heroAmount)
            ChangeBadge(change: summary.change)
            FigureView(figure: summary.lastMonth)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilityLabel)
    }
}
/// A top-category line: icon, name and amount, one accessibility element.
private struct HomeCategoryRow: View {
    let row: InsightsRow
    let identifier: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 12) {
                if case .category(let symbolName, let colorToken) = row.icon {
                    CategoryIconView(symbolName: symbolName, colorToken: colorToken)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.title).textRole(.rowTitle)
                    Text(verbatim: row.countText).textRole(.rowDetail)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                AmountText(text: row.amountText)
                if let share = row.shareText { Text(verbatim: share).textRole(.rowMeta) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }
}
