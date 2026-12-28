import SwiftUI
/// Shown on Home while the latest automated capture carried no payment details (requirement 23.3). The
/// "Fix setup" button opens the Automation Guide (23.4). The message is one accessibility element with the
/// whole text, and the button is its own element after it.
struct EmptyCaptureWarningBanner: View {
    let onFix: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The icon sits above the text at accessibility sizes, so the text keeps the full width instead of a narrow column.
    private var messageLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            messageLayout {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(TextRole.sectionTitle.font)
                    .imageScale(.large)
                    // Grows with the text only up to AX1, so the words keep the width at the largest sizes.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("automation.emptyCapture.title").textRole(.rowTitle)
                    Text("automation.emptyCapture.detail").textRole(.rowDetail)
                }
                // Show every line at large text sizes instead of truncating the detail.
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("overview.emptyCaptureWarning")
            Button("automation.emptyCapture.fix", action: onFix)
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .accessibilityHint(Text("automation.emptyCapture.fix.hint"))
                .accessibilityIdentifier("overview.emptyCaptureWarning.fix")
        }
        .bannerCard()
    }
}
