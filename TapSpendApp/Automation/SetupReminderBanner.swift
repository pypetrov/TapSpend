import SwiftUI

/// Shown on Home until the first automated capture arrives; tapping it opens the guide (5.4).
struct SetupReminderBanner: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .font(TextRole.sectionTitle.font)
                    .imageScale(.large)
                    // Grows with the text only up to AX1, so the words keep the width at the largest sizes.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("automation.reminder.title").textRole(.rowTitle)
                    Text("automation.reminder.detail").textRole(.rowDetail)
                }
                // Show every line at large text sizes instead of truncating the detail.
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .bannerCard()
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("automation.reminder.hint"))
        .accessibilityIdentifier("overview.setupReminder")
    }
}
