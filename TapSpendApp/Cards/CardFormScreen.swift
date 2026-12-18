import SwiftUI

/// Add or edit one card, shown in a sheet. The Wallet name can be typed only when adding.
struct CardFormScreen: View {
    @State private var model: CardFormModel
    let quickSets: (any QuickSetStoring)?
    let onFinished: () -> Void

    init(
        store: any CardManaging,
        quickSets: (any QuickSetStoring)?,
        mode: CardFormModel.Mode,
        onFinished: @escaping () -> Void
    ) {
        _model = State(initialValue: CardFormModel(store: store, mode: mode))
        self.quickSets = quickSets
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            Form {
                namesSection
                Section("card.form.preview") { preview }
                Section("card.form.color") {
                    ColorTokenPicker(selection: $model.colorToken)
                }
                quickCategoriesSection
            }
            .navigationTitle(title)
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
            .task { await model.load() }
        }
        .interactiveDismissDisabled(model.isSaving)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.form")
    }

    private var title: LocalizedStringKey {
        model.mode == .add ? "card.form.addTitle" : "card.form.editTitle"
    }

    private var namesSection: some View {
        Section {
            if model.isWalletNameEditable {
                TextField("card.form.walletName", text: $model.walletName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("card.form.walletName")
            } else {
                LabeledContent("card.form.walletName") { Text(model.walletName) }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("card.form.walletName.readonly")
            }
            TextField("card.form.displayName", text: $model.displayName)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .accessibilityIdentifier("card.form.displayName")
        } footer: {
            if let message = model.message {
                Text(message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("card.form.message")
            } else {
                if model.isWalletNameEditable {
                    Text("card.form.walletName.hintAdd")
                } else {
                    Text("card.form.walletName.hintEdit")
                }
            }
        }
    }

    private var preview: some View {
        let shown = model.displayName.isEmpty ? model.walletName : model.displayName
        return HStack(spacing: 12) {
            CategoryIconView(symbolName: CardStyle.symbolName, colorToken: model.colorToken)
            Text(shown.isEmpty ? String(localized: "card.form.displayName") : shown)
                .foregroundStyle(shown.isEmpty ? .secondary : .primary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("card.form.preview")
    }

    /// Only a registered card has a quick set to edit; it opens the editor from the quick-category settings.
    @ViewBuilder
    private var quickCategoriesSection: some View {
        if let card = model.editedCard, let quickSets {
            Section {
                NavigationLink("card.form.quickCategories") {
                    QuickSetEditorScreen(title: card.displayName, store: quickSets, target: .card(card.id))
                }
                .accessibilityIdentifier("card.form.quickCategories")
            }
        }
    }

    private func save() {
        Task { if await model.save() { onFinished() } }
    }
}
