#if DEBUG
import ExpenseCore
import SwiftUI

/// Every Text_Role and shared component on one screen, for the screenshot review of requirement 37. Debug builds
/// only, behind `-tapspend.uiTest.typeSpecimen YES`; the sample words are fixtures, not app text.
struct TypeSpecimenView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "EUR · This month").textRole(.eyebrow)
                        AmountText(text: "€1,234.56", role: .heroAmount)
                        ChangeBadge(change: ChangeText(direction: .more, text: "€12.00 more than last month"))
                        ChangeBadge(change: ChangeText(direction: .less, text: "€5.00 less than last month"))
                        ChangeBadge(change: ChangeText(direction: .same, text: "Same as last month"))
                    }
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                        GridRow {
                            FigureView(figure: FigureText(label: "Spent so far", value: "€80.00"))
                            FigureView(figure: FigureText(label: "Projected", value: "€91.85"))
                        }
                    }
                }
                Section {
                    Text(verbatim: "Spending pace").textRole(.sectionTitle)
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "Lidl").textRole(.rowTitle)
                            Text(verbatim: "Groceries · Revolut Visa").textRole(.rowDetail)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            AmountText(text: "€42.50")
                            Text(verbatim: "9:41 AM").textRole(.rowMeta)
                        }
                    }
                    Label { Text(verbatim: "Amount needs review") } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                        .textRole(.status)
                    Text(verbatim: "Unknown merchant").textRole(.rowTitle, level: .secondary)
                    Text(verbatim: "Tap a day to compare it with the previous period").textRole(.hint)
                    Text(verbatim: "See all").textRole(.link)
                    Text(verbatim: "16  17  18  19").textRole(.chartLabel)
                    HStack {
                        StepBadge(number: 3)
                        Text("In the new shortcut, add **Log Apple Pay Payment**.").textRole(.body)
                    }
                }
            }
            .navigationTitle(Text(verbatim: "Type specimen"))
        }
        .accessibilityIdentifier("typeSpecimen")
    }
}
#endif
