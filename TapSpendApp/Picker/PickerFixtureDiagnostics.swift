import Observation
import SwiftUI
/// Debug-only: shows the picker fixture's progress while it runs and its error if it fails, so a UI
/// test can report why the picker did not open instead of timing out. Nothing is drawn once the
/// fixture has finished successfully, and a Release build has no such view.
struct PickerFixtureDiagnostics: View {
    let report: PickerFixture.Report
    var body: some View {
        if let error = report.error {
            banner(error, identifier: "picker.fixture.error", color: .red)
        } else if !report.isFinished {
            banner("Picker fixture: \(report.stage)", identifier: "picker.fixture.stage", color: .orange)
        }
    }
    private func banner(_ text: String, identifier: String, color: Color) -> some View {
        Text(verbatim: text)
            .textRole(.hint, level: .primary)
            .padding(8)
            .background(color.opacity(0.85), in: .rect(cornerRadius: 8))
            .padding()
            .accessibilityIdentifier(identifier)
    }
}

/// Debug-only: what the picker did with the user's last choice ("choosing", then the result and
/// whether the completion ran), so a UI test that finds the picker still open can say why.
/// It sits on the picker itself because the shell's own banner is covered while the picker shows.
@MainActor
@Observable
final class PickerChoiceReport {
    /// Nil until the user has chosen a category.
    private(set) var status: String?
    func choosing() { status = "choosing" }
    func chose(_ result: CategoryPickerModel.ChooseResult) { status = "chose \(result)" }
    /// `PickerCompletion` has acted on the result (haptic, data refresh and close for an assignment).
    func completionRan() { status = (status ?? "") + ", completion ran" }
}

extension View {
    /// Shows `report` over the picker in a Debug build; does nothing in a Release build.
    @ViewBuilder
    func pickerChoiceDiagnostics(_ report: PickerChoiceReport) -> some View {
        #if DEBUG
        overlay(alignment: .top) {
            if let status = report.status {
                Text(verbatim: "Picker: \(status)")
                    .textRole(.hint, level: .primary)
                    .padding(6)
                    .background(.orange.opacity(0.85), in: .rect(cornerRadius: 6))
                    .accessibilityIdentifier("picker.choice")
                    .allowsHitTesting(false)
            }
        }
        #else
        self
        #endif
    }
}
