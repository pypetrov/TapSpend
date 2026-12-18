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
            .font(.caption)
            .padding(8)
            .background(color.opacity(0.85), in: .rect(cornerRadius: 8))
            .padding()
            .accessibilityIdentifier(identifier)
    }
}
