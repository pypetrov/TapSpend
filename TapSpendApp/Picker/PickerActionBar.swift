import SwiftUI

/// Skip and Discard, side by side (requirements 10.11 and 10.12). Skip acts at once. Discard deletes
/// the payment, so it first asks for confirmation with a destructive button.
struct PickerActionBar: View {
    let isDisabled: Bool
    let onSkip: () -> Void
    let onDiscard: () -> Void
    @State private var isConfirmingDiscard = false

    var body: some View {
        HStack(spacing: 12) {
            Button("picker.skip", action: onSkip)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("picker.skip")
            Button("picker.discard", role: .destructive) { isConfirmingDiscard = true }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("picker.discard")
        }
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .disabled(isDisabled)
        .confirmationDialog("picker.discard.confirm.title", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("picker.discard.confirm.action", role: .destructive, action: onDiscard)
                .accessibilityIdentifier("picker.discard.confirm")
            Button("picker.discard.confirm.cancel", role: .cancel) {}
        } message: {
            Text("picker.discard.confirm.message")
        }
    }
}
