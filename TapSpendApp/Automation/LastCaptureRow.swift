import ExpenseCore
import SwiftUI

/// Settings row with the date and time of the latest automated capture (requirement 5.5).
struct LastCaptureRow: View {
    let setup: AutomationSetupState

    var body: some View {
        LabeledContent {
            Text(setup.lastCaptureText() ?? String(localized: "automation.lastCapture.none"))
        } label: {
            Text("automation.lastCapture.label")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.lastCapture")
    }
}
