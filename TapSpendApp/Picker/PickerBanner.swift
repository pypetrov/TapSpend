import SwiftUI
/// A rounded message on a native material with a leading symbol. Used for the duplicate warning,
/// the amount prompt and save errors, so they share one look.
struct PickerBanner<Content: View>: View {
    let systemImage: String
    let tint: Color
    @ViewBuilder let content: Content
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) { content }
                // Show every line at large text sizes instead of truncating.
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
/// Shown while the payment is marked as a possible duplicate (requirement 10.16). It sits in the
/// picker's bottom bar, where task 8.4 adds the Discard action next to it.
struct DuplicateWarningBanner: View {
    var body: some View {
        PickerBanner(systemImage: "exclamationmark.triangle.fill", tint: .orange) {
            Text("picker.duplicate.title").font(.subheadline.weight(.semibold))
            Text("picker.duplicate.detail").font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("picker.duplicateWarning")
    }
}
