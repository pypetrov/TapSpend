import ExpenseCore
import SwiftUI

/// Settings > Data management: bulk deletion, deletion by period, the link to the Cards page and
/// Reset all data (requirement 25). It is the only place for these actions; card merges and card
/// deletions stay on the Cards page (requirement 26).
struct DataManagementScreen: View {
    let dependencies: AppDependencies
    let coordinator: DestructiveActionCoordinator
    let cards: any CardManaging
    /// Tells the app that stored data changed, so every screen reloads.
    let onChange: @MainActor () -> Void
    @State private var backup: BackupModel

    init(dependencies: AppDependencies, coordinator: DestructiveActionCoordinator, cards: any CardManaging,
         onChange: @escaping @MainActor () -> Void) {
        self.dependencies = dependencies
        self.coordinator = coordinator
        self.cards = cards
        self.onChange = onChange
        _backup = State(initialValue: BackupModel(coordinator: coordinator, preferences: dependencies.preferences, onChange: onChange))
    }

    var body: some View {
        List {
            BackupSection(model: backup)
            Section("data.section.payments") {
                NavigationLink("data.select.title") {
                    PaymentSelectionScreen(
                        model: PaymentSelectionModel(
                            expenses: dependencies.repository, cards: cards, coordinator: coordinator, onChange: onChange))
                }
                .accessibilityIdentifier("data.select")
                NavigationLink("data.period.title") {
                    PeriodDeletionScreen(
                        filter: OverviewFilterModel(store: CatalogFilterOptions(dependencies: dependencies)),
                        model: PeriodDeletionModel(coordinator: coordinator, onChange: onChange))
                }
                .accessibilityIdentifier("data.period")
            }
            Section("data.section.cards") {
                NavigationLink("data.cards.link") {
                    CardListScreen(store: cards, quickSets: dependencies.quickSets, coordinator: coordinator, onChange: onChange)
                }
                .accessibilityIdentifier("data.cards")
            }
            Section("data.section.reset") {
                NavigationLink("data.reset.title") {
                    ResetScreen(model: ResetModel(coordinator: coordinator, cards: cards, onChange: onChange))
                }
                .accessibilityIdentifier("data.reset")
            }
        }
        .navigationTitle("data.title")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("data.screen")
    }
}

/// Multi-select deletion of payments (requirement 25.3).
struct PaymentSelectionScreen: View {
    @State private var model: PaymentSelectionModel
    @State private var isConfirming = false

    init(model: PaymentSelectionModel) { _model = State(initialValue: model) }

    var body: some View {
        content
            .navigationTitle("data.select.nav")
            .navigationBarTitleDisplayMode(.inline)
            .environment(\.editMode, .constant(.active))
            .toolbar {
                Button("data.select.delete", role: .destructive) { isConfirming = true }
                    .disabled(model.selection.isEmpty || model.isWorking)
                    .accessibilityIdentifier("data.select.delete")
            }
            .confirmationDialog(
                Text(verbatim: DataText.deleteTitle(model.selectedCount)), isPresented: $isConfirming, titleVisibility: .visible
            ) {
                Button("data.delete.confirm", role: .destructive) { Task { await model.deleteSelected() } }
                    .accessibilityIdentifier("data.delete.confirm")
                Button("data.delete.cancel", role: .cancel) {}
            }
            .task { await model.observe() }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoaded && model.rows.isEmpty {
            VStack(spacing: 12) {
                Text("data.select.empty")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("data.select.empty")
                resultText
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(selection: $model.selection) {
                ForEach(model.rows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: row.title).textRole(.rowTitle)
                        Text(verbatim: row.detail).textRole(.rowDetail)
                        Text(row.date, format: .dateTime.day().month().year().hour().minute())
                            .textRole(.rowMeta)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("data.select.row.\(row.id.uuidString)")
                    .tag(row.id)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("data.select.list")
            // Outside the list, so the list holds only payments.
            .safeAreaInset(edge: .bottom) {
                if model.result != nil {
                    resultText
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.bar)
                }
            }
        }
    }

    @ViewBuilder
    private var resultText: some View {
        if let result = model.result {
            Text(verbatim: result.message)
                .accessibilityIdentifier("data.result")
        }
    }
}

/// Deletion of every payment of a period, with the count shown first (requirement 25.4).
struct PeriodDeletionScreen: View {
    @State private var filter: OverviewFilterModel
    @State private var model: PeriodDeletionModel
    @State private var isConfirming = false

    init(filter: OverviewFilterModel, model: PeriodDeletionModel) {
        _filter = State(initialValue: filter)
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Section {
                Picker("data.period.label", selection: periodBinding) {
                    ForEach(PeriodChoice.allCases) { choice in Text(choice.title).tag(choice) }
                }
                .accessibilityIdentifier("data.period.picker")
                if let label = filter.customRangeLabel {
                    Text(verbatim: label).foregroundStyle(.secondary)
                }
            }
            Section {
                if let count = model.count {
                    Text(verbatim: DataText.periodCount(count))
                        .accessibilityIdentifier("data.period.count")
                } else {
                    ProgressView()
                }
                Button("data.period.button", role: .destructive) { isConfirming = true }
                    .disabled((model.count ?? 0) == 0 || model.isWorking)
                    .accessibilityIdentifier("data.period.delete")
            }
            if let result = model.result {
                Section {
                    Text(verbatim: result.message).accessibilityIdentifier("data.result")
                }
            }
        }
        .navigationTitle("data.period.nav")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: customRangeBinding) { CustomRangeSheet(model: filter) }
        .task(id: filter.query.interval) { await model.refreshCount(in: filter.query.interval) }
        .confirmationDialog(
            Text(verbatim: DataText.deleteTitle(model.count ?? 0)), isPresented: $isConfirming, titleVisibility: .visible
        ) {
            Button("data.delete.confirm", role: .destructive) {
                Task { await model.delete(in: filter.query.interval) }
            }
            .accessibilityIdentifier("data.delete.confirm")
            Button("data.delete.cancel", role: .cancel) {}
        }
    }

    private var periodBinding: Binding<PeriodChoice> {
        Binding(get: { filter.periodChoice }, set: { filter.select($0) })
    }

    private var customRangeBinding: Binding<Bool> {
        Binding(get: { filter.isEditingCustomRange }, set: { if !$0 { filter.cancelCustomRange() } })
    }
}

/// Reset all data: what is removed and kept, and a button that stays disabled until the word RESET
/// is typed (requirements 25.8 and 25.12).
struct ResetScreen: View {
    @State private var model: ResetModel
    @State private var isConfirming = false

    init(model: ResetModel) { _model = State(initialValue: model) }

    var body: some View {
        Form {
            Section {
                Text("data.reset.removes")
                Text("data.reset.keeps").foregroundStyle(.secondary)
            }
            Section {
                TextField("data.reset.field", text: $model.typedText)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("data.reset.field")
                Button("data.reset.button", role: .destructive) { isConfirming = true }
                    .disabled(!model.canReset)
                    .accessibilityIdentifier("data.reset.button")
            }
            if let result = model.result {
                Section {
                    Text(verbatim: result.message).accessibilityIdentifier("data.result")
                }
            }
        }
        .navigationTitle("data.reset.nav")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.loadCounts() }
        .confirmationDialog(
            Text("data.reset.confirm.title"), isPresented: $isConfirming, titleVisibility: .visible
        ) {
            Button("data.reset.button", role: .destructive) { Task { await model.reset() } }
                .accessibilityIdentifier("data.reset.confirm")
            Button("data.delete.cancel", role: .cancel) {}
        } message: {
            Text(verbatim: model.confirmationMessage)
        }
    }
}
