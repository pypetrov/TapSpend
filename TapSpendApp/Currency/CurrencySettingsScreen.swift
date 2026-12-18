import ExpenseCore
import SwiftUI

/// Settings > Currency: the currencies offered for the default, with the current one marked.
struct CurrencySettingsScreen: View {
    @State private var model: CurrencySettingsModel

    init(preferences: AppPreferences) {
        _model = State(initialValue: CurrencySettingsModel(preferences: preferences))
    }

    var body: some View {
        List {
            Section {
                ForEach(model.options) { option in
                    row(for: option)
                }
            } footer: {
                Text("currency.footer")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("currency.list")
        .navigationTitle("currency.title")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(for option: CurrencySettingsModel.Option) -> some View {
        let isSelected = option.code == model.selected
        return Button { model.select(option.code) } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(verbatim: "\(option.code.rawValue) · \(option.name)")
                    Text(verbatim: option.example)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("currency.option.\(option.code.rawValue)")
    }
}
