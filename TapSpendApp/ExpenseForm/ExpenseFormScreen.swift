import SwiftUI
/// Adds a manual expense, or edits or deletes a stored one (requirement 12), in a sheet.
///
/// Save is disabled until the form is valid, and a closed form with unsaved changes asks before it
/// discards them. Deleting asks first, with a destructive button. After a save or delete the app is told
/// its data changed, so Home and the Inbox reload, and the form closes.
struct ExpenseFormScreen: View {
    @State private var model: ExpenseFormModel
    let haptics: any HapticFeedback
    /// Tells the app that expenses changed (`AppSession.dataDidChange`).
    let onDataChanged: () -> Void
    /// Closes the sheet (the router's `dismiss`).
    let onClose: () -> Void
    @State private var isConfirmingDiscard = false
    @State private var isConfirmingDelete = false
    init(
        mode: ExpenseFormModel.Mode, dependencies: AppDependencies,
        haptics: any HapticFeedback = SystemHaptics(),
        onDataChanged: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        _model = State(initialValue: ExpenseFormModel(
            store: LiveExpenseFormStore(dependencies: dependencies), mode: mode,
            defaultCurrency: dependencies.preferences.defaultCurrency
        ))
        self.haptics = haptics
        self.onDataChanged = onDataChanged
        self.onClose = onClose
    }
    var body: some View {
        NavigationStack {
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("expense.form.cancel", action: cancel)
                            .accessibilityIdentifier("expense.form.cancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("expense.form.save") { finish { await model.save() } }
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("expense.form.save")
                    }
                }
        }
        // A swipe down would drop the typed values without asking; Cancel asks.
        .interactiveDismissDisabled(model.hasUnsavedChanges || model.isSaving)
        .confirmationDialog("expense.form.discard.title", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("expense.form.discard.action", role: .destructive, action: onClose)
                .accessibilityIdentifier("expense.form.discard.confirm")
            Button("expense.form.discard.keepEditing", role: .cancel) {}
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("expense.form")
        .task { await model.observe() }
    }
    private var title: LocalizedStringKey {
        model.mode == .add ? "expense.form.addTitle" : "expense.form.editTitle"
    }
    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .ready:
            form
        case .notFound:
            ContentUnavailableView {
                Label("expense.form.notFound.title", systemImage: "questionmark.folder")
            } description: {
                Text("expense.form.notFound.detail")
            }
        case .loadFailed:
            ContentUnavailableView {
                Label("expense.form.failed.title", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("expense.form.failed.retry") { Task { await model.retry() } }
                    .accessibilityIdentifier("expense.form.retry")
            }
        }
    }
    private var form: some View {
        Form {
            ExpenseAmountSection(model: model)
            ExpenseCategorySection(model: model)
            ExpenseDetailsSection(model: model)
            if let message = model.saveMessage {
                Section {
                    Text(message)
                        .textRole(.body, level: .error)
                        .accessibilityIdentifier("expense.form.message")
                }
            }
            if model.editedID != nil { deleteSection }
        }
        // The decimal keyboard has no return key; scrolling to the categories puts it away.
        .scrollDismissesKeyboard(.immediately)
        .disabled(model.isSaving)
    }
    private var deleteSection: some View {
        Section {
            Button("expense.form.delete", role: .destructive) { isConfirmingDelete = true }
                .accessibilityIdentifier("expense.form.delete")
                .confirmationDialog("expense.form.delete.title", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                    Button("expense.form.delete.action", role: .destructive) { finish { await model.delete() } }
                        .accessibilityIdentifier("expense.form.delete.confirm")
                    Button("expense.form.delete.cancel", role: .cancel) {}
                } message: {
                    Text("expense.form.delete.message")
                }
        }
    }
    private func cancel() {
        if model.hasUnsavedChanges { isConfirmingDiscard = true } else { onClose() }
    }
    /// Runs a save or delete; when it is stored, gives the success haptic, tells the app and closes the form.
    private func finish(_ command: @escaping @MainActor () async -> Bool) {
        Task {
            guard await command() else { return }
            haptics.success()
            onDataChanged()
            onClose()
        }
    }
}
