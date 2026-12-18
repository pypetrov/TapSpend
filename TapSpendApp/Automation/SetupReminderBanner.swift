import SwiftUI

/// Shown on Home until the first automated capture arrives; tapping it opens the guide (5.4).
struct SetupReminderBanner: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("automation.reminder.title").font(.headline)
                    Text("automation.reminder.detail").font(.subheadline).foregroundStyle(.secondary)
                }
                // Show every line at large text sizes instead of truncating the detail.
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding()
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("automation.reminder.hint"))
        .accessibilityIdentifier("overview.setupReminder")
    }
}
