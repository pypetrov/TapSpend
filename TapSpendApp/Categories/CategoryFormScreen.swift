import SwiftUI

/// Add or edit one category, shown in a sheet.
struct CategoryFormScreen: View {
    @State private var model: CategoryFormModel
    let onFinished: () -> Void

    init(store: any CategoryManaging, mode: CategoryFormModel.Mode, onFinished: @escaping () -> Void) {
        _model = State(initialValue: CategoryFormModel(store: store, mode: mode))
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                Section("category.form.preview") { preview }
                Section("category.form.symbol") {
                    SymbolPicker(selection: $model.symbolName, colorToken: model.colorToken)
                }
                Section("category.form.color") {
                    ColorTokenPicker(selection: $model.colorToken)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("category.form.cancel", action: onFinished)
                        .accessibilityIdentifier("category.form.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("category.form.save") { save() }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("category.form.save")
                }
            }
            .task { await model.load() }
        }
        .interactiveDismissDisabled(model.isSaving)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("category.form")
    }

    private var title: LocalizedStringKey {
        model.mode == .add ? "category.form.addTitle" : "category.form.editTitle"
    }

    private var nameSection: some View {
        Section {
            TextField("category.form.name", text: $model.name)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .accessibilityIdentifier("category.form.name")
        } footer: {
            if let message = model.message {
                Text(message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("category.form.message")
            }
        }
    }

    private var preview: some View {
        HStack(spacing: 12) {
            CategoryIconView(symbolName: model.symbolName, colorToken: model.colorToken)
            Text(model.name.isEmpty ? String(localized: "category.form.name") : model.name)
                .foregroundStyle(model.name.isEmpty ? .secondary : .primary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("category.form.preview")
    }

    private func save() {
        Task { if await model.save() { onFinished() } }
    }
}
