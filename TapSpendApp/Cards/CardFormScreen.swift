import ExpenseCore
import SwiftUI

/// Edits one card, shown in a sheet: its display name and color, its Wallet names (read-only), its
/// quick categories and the merge into another card.
struct CardFormScreen: View {
    @State private var model: CardFormModel
    let store: any CardManaging
    let quickSets: (any QuickSetStoring)?
    let coordinator: DestructiveActionCoordinator?
    let onChange: @MainActor () -> Void
    let onFinished: () -> Void
    @State private var deletion: CardDeletionModel?
    @State private var isConfirmingDelete = false

    init(
        store: any CardManaging,
        quickSets: (any QuickSetStoring)?,
        card: CardSnapshot,
        coordinator: DestructiveActionCoordinator? = nil,
        onChange: @escaping @MainActor () -> Void = {},
        onFinished: @escaping () -> Void
    ) {
        _model = State(initialValue: CardFormModel(store: store, card: card))
        self.store = store
        self.quickSets = quickSets
        self.coordinator = coordinator
        self.onChange = onChange
        self.onFinished = onFinished
        _deletion = State(initialValue: coordinator.map {
            CardDeletionModel(cardID: card.id, store: store, coordinator: $0, onChange: onChange)
        })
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
                deleteSection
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

    /// "Delete card", with a confirmation that states how many payments become Unknown card (requirement 25.13).
    @ViewBuilder
    private var deleteSection: some View {
        if let deletion {
            Section {
                Button("card.delete.button", role: .destructive) { isConfirmingDelete = true }
                    .disabled(deletion.isDeleting)
                    .accessibilityIdentifier("card.form.delete")
                    .confirmationDialog(
                        "card.delete.title", isPresented: $isConfirmingDelete, titleVisibility: .visible
                    ) {
                        Button("card.delete.button", role: .destructive) {
                            Task { if await deletion.delete() { onFinished() } }
                        }
                        .accessibilityIdentifier("card.delete.confirm")
                        Button("data.delete.cancel", role: .cancel) {}
                    } message: {
                        Text(verbatim: deletion.confirmationMessage)
                    }
            } footer: {
                if let issue = deletion.issue {
                    Text(issue.message).foregroundStyle(.red).accessibilityIdentifier("card.form.deleteMessage")
                }
            }
            .task { await deletion.loadCount() }
        }
    }

    private func save() {
        Task { if await model.save() { onFinished() } }
    }
}
