import SwiftUI

/// The custom period: a start and an end day. Dates in the wrong order keep the previous period and
/// show a message here (requirement 13.9); the sheet closes only when the range is accepted.
struct CustomRangeSheet: View {
    @Bindable var model: OverviewFilterModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("overview.custom.start", selection: $model.draftStart, displayedComponents: .date)
                        .accessibilityIdentifier("overview.filter.custom.start")
                    DatePicker("overview.custom.end", selection: $model.draftEnd, displayedComponents: .date)
                        .accessibilityIdentifier("overview.filter.custom.end")
                } footer: {
                    if let issue = model.periodIssue {
                        Text(issue.message)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("overview.filter.custom.message")
                    }
                }
            }
            .navigationTitle("overview.custom.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("overview.custom.cancel") { model.cancelCustomRange() }
                        .accessibilityIdentifier("overview.filter.custom.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("overview.custom.apply") { model.applyCustomRange() }
                        .accessibilityIdentifier("overview.filter.custom.apply")
                }
            }
        }
        .presentationDetents([.medium])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.filter.custom")
    }
}

extension OverviewFilterModel.PeriodIssue {
    /// What the sheet says when the period was refused. Both messages say which period stays.
    var message: LocalizedStringKey {
        switch self {
        case .reversedDates: "overview.period.issue.reversed"
        case .unavailable: "overview.period.issue.unavailable"
        }
    }
}
