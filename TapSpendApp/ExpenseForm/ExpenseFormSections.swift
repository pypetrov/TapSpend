import ExpenseCore
import SwiftUI
/// The amount with its currency menu beside it, and under them the problem with the amount or, when it
/// is valid, the amount as it will be shown.
struct ExpenseAmountSection: View {
    @Bindable var model: ExpenseFormModel
    var body: some View {
        Section {
            HStack(spacing: 12) {
                TextField("expense.form.amount", text: $model.fields.amountText)
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier("expense.form.amount")
                Picker("expense.form.currency", selection: $model.fields.currency) {
                    ForEach(model.currencyOptions, id: \.self) { code in
                        Text(verbatim: code.rawValue).tag(code)
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()
                .accessibilityIdentifier("expense.form.currency")
            }
        } footer: {
            if let message = model.amountMessage {
                Text(message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("expense.form.amountMessage")
            } else if let preview = model.amountPreview {
                Text(verbatim: preview)
                    .accessibilityIdentifier("expense.form.amountPreview")
            }
        }
    }
}
/// The categories the form offers, one row each, with a check on the chosen one.
struct ExpenseCategorySection: View {
    @Bindable var model: ExpenseFormModel
    var body: some View {
        Section {
            ForEach(model.selectableCategories) { category in
                row(for: category)
            }
        } header: {
            // In the header, above the list, so the reason is seen without scrolling to the end.
            VStack(alignment: .leading, spacing: 4) {
                Text("expense.form.category")
                if let message = model.categoryMessage {
                    Text(message)
                        .textCase(nil)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("expense.form.categoryMessage")
                }
            }
        }
    }
    private func row(for category: CategorySnapshot) -> some View {
        let isChosen = model.fields.categoryID == category.id
        return Button {
            model.fields.categoryID = category.id
        } label: {
            HStack(spacing: 12) {
                CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken)
                Text(category.name)
                    .foregroundStyle(.primary)
                if category.isArchived {
                    Text("expense.form.category.archived")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if isChosen {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("expense.form.category.\(PickerText.tileKey(for: category))")
    }
}
/// The payment date, the card (or none), the merchant and the note.
struct ExpenseDetailsSection: View {
    @Bindable var model: ExpenseFormModel
    var body: some View {
        Section {
            DatePicker("expense.form.date", selection: $model.fields.paymentDate)
                .accessibilityIdentifier("expense.form.date")
            Picker("expense.form.card", selection: $model.fields.cardID) {
                Text("expense.form.card.none").tag(UUID?.none)
                ForEach(model.cards) { card in
                    Label {
                        Text(card.displayName)
                    } icon: {
                        Image(systemName: CardStyle.symbolName)
                    }
                    .tag(Optional(card.id))
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("expense.form.card")
            TextField("expense.form.merchant", text: $model.fields.merchant)
                .textInputAutocapitalization(.words)
                .accessibilityIdentifier("expense.form.merchant")
            TextField("expense.form.note", text: $model.fields.note, axis: .vertical)
                .lineLimit(1...4)
                .accessibilityIdentifier("expense.form.note")
        }
    }
}
