import SwiftUI
/// Inline amount entry for a payment captured without a readable amount (requirement 10.15).
/// Saving does not file the payment; the tiles stay the only way to choose a category.
struct AmountEntryView: View {
    /// True after a category was tapped without an amount: the prompt turns into the error.
    let isRequired: Bool
    /// What Wallet sent when the amount could not be read, or nil when it sent nothing.
    var walletText: String?
    /// Saves the typed text and reports what happened; `.invalidAmount` is explained under the field.
    let onSave: @MainActor (String) async -> CategoryPickerModel.EditResult
    @State private var text = ""
    @State private var issue: AmountEntry.Issue?
    @FocusState private var isFocused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            prompt
            if let walletText {
                Text("picker.amount.walletSent \(walletText)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("picker.amountEntry.walletText")
            }
            // Field and button side by side, stacked when large text leaves too little width.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { field; saveButton }
                VStack(spacing: 12) { field; saveButton }
            }
            if let issue {
                Text(issue.message)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("picker.amountEntry.error")
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isRequired ? Color.red : Color.clear, lineWidth: 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("picker.amountEntry")
    }
    private var prompt: some View {
        Label {
            Text(isRequired ? LocalizedStringKey("picker.notice.amountRequired") : LocalizedStringKey("picker.amount.prompt"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isRequired ? Color.red : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isRequired ? "exclamationmark.circle.fill" : "banknote")
                .foregroundStyle(isRequired ? Color.red : Color.accentColor)
        }
    }
    private var field: some View {
        TextField("picker.amount.placeholder", text: $text)
            .keyboardType(.decimalPad)
            .focused($isFocused)
            .padding(10)
            .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onChange(of: text) { issue = nil }
            .accessibilityIdentifier("picker.amountEntry.field")
    }
    private var saveButton: some View {
        Button("picker.amount.save") { Task { await save() } }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("picker.amountEntry.save")
    }
    private func save() async {
        switch await onSave(text) {
        case .invalidAmount(let found): issue = found
        case .saved: isFocused = false
        case .failed, .expenseMissing, .ignored: break
        }
    }
}
