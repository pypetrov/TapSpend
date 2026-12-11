import ExpenseCore
import SwiftUI

/// The Overview shows how many payments are waiting. The full Home screen is built in later
/// tasks; this view already reloads on every data change and app activation.
struct OverviewView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var pendingCount: Int?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "creditcard")
                .font(.system(size: 44))
                .accessibilityHidden(true)
            Text("TapSpend")
                .font(.largeTitle.bold())
            if let pendingCount, pendingCount > 0 {
                Text("\(pendingCount) payments need a category")
                    .accessibilityIdentifier("overview.pending")
            }
        }
        .padding()
        .accessibilityIdentifier("overview")
        .task(id: session.refreshToken) {
            pendingCount = (try? await dependencies.repository.pending())?.count
        }
    }
}

/// Stand-in until the manual entry form is built.
struct AddExpensePlaceholderView: View {
    let session: AppSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Add expense")
                .navigationTitle("Add expense")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { dismiss() } }
        }
        .accessibilityIdentifier("destination.add")
    }
}

/// Stand-in until the settings screen is built.
struct SettingsPlaceholderView: View {
    let session: AppSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Settings")
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { dismiss() } }
        }
        .accessibilityIdentifier("destination.settings")
    }
}

/// Stand-in until the category picker is built.
struct CategoryPickerPlaceholderView: View {
    let session: AppSession
    let expenseID: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Choose a category")
                .navigationTitle("Category")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { dismiss() } }
        }
        .accessibilityIdentifier("destination.categoryPicker")
    }
}
