import ExpenseCore
import SwiftUI

/// Edits one card, shown in a sheet: its display name and color, its Wallet names (read-only), its
/// quick categories and the merge into another card.
struct CardFormScreen: View {
    @State private var model: CardFormModel
    let store: any CardManaging
    let quickSets: (any QuickSetStoring)?
    let onFinished: () -> Void

    init(
        store: any CardManaging,
        quickSets: (any QuickSetStoring)?,
        card: CardSnapshot,
        onFinished: @escaping () -> Void
    ) {
        _model = State(initialValue: CardFormModel(store: store, card: card))
        self.store = store
        self.quickSets = quickSets
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                walletNamesSection
                Section("card.form.preview") { preview }
                Section("card.form.color") {
                    ColorTokenPicker(selection: $model.colorToken)
                }
                quickCategoriesSection
                mergeSection
            }
            .navigationTitle("card.form.editTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("card.form.cancel", action: onFinished)
                        .accessibilityIdentifier("card.form.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("card.form.save") { save() }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("card.form.save")
                }
            }
        }
        .interactiveDismissDisabled(model.isSaving)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.form")
    }

    private var nameSection: some View {
        Section {
            TextField("card.form.displayName", text: $model.displayName)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .accessibilityIdentifier("card.form.displayName")
        } footer: {
            if let message = model.message {
                Text(message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("card.form.message")
            }
        }
    }

    /// The Wallet names that link payments to this card. Read-only: they come from payments.
    private var walletNamesSection: some View {
        Section {
            ForEach(model.walletNames, id: \.self) { name in
                Text(verbatim: name)
                    .accessibilityIdentifier("card.form.walletName")
            }
        } header: {
            Text("card.form.walletNames")
        } footer: {
            Text("card.form.walletNames.hint")
        }
    }

    private var preview: some View {
        HStack(spacing: 12) {
            CategoryIconView(symbolName: CardStyle.symbolName, colorToken: model.colorToken)
            Text(model.displayName.isEmpty ? String(localized: "card.form.displayName") : model.displayName)
                .foregroundStyle(model.displayName.isEmpty ? .secondary : .primary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("card.form.preview")
    }

    /// Opens the editor of this card's quick categories from the quick-category settings.
    @ViewBuilder
    private var quickCategoriesSection: some View {
        if let quickSets {
            Section {
                NavigationLink("card.form.quickCategories") {
                    QuickSetEditorScreen(title: model.card.displayName, store: quickSets, target: .card(model.card.id))
                }
                .accessibilityIdentifier("card.form.quickCategories")
            }
        }
    }

    private var mergeSection: some View {
        Section {
            NavigationLink("card.form.merge") {
                CardMergeScreen(store: store, sourceID: model.card.id, onMerged: onFinished)
            }
            .accessibilityIdentifier("card.form.merge")
        } footer: {
            Text("card.form.merge.hint")
        }
    }

    private func save() {
        Task { if await model.save() { onFinished() } }
    }
}
