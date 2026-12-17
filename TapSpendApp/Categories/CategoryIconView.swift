import SwiftUI

/// A category's symbol on its color. Decorative: the name next to it is what VoiceOver reads.
struct CategoryIconView: View {
    let symbolName: String
    let colorToken: String
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 32

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(CategoryStyle.color(for: colorToken).gradient, in: .circle)
            .accessibilityHidden(true)
    }
}
