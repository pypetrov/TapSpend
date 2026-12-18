import SwiftUI
/// A category's symbol on its color. Decorative: the name next to it is what VoiceOver reads.
/// `baseSize` is the diameter at the default text size; it grows with Dynamic Type.
struct CategoryIconView: View {
    let symbolName: String
    let colorToken: String
    @ScaledMetric private var size: CGFloat
    init(symbolName: String, colorToken: String, baseSize: CGFloat = 32) {
        self.symbolName = symbolName
        self.colorToken = colorToken
        _size = ScaledMetric(wrappedValue: baseSize, relativeTo: .body)
    }
    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(CategoryStyle.color(for: colorToken).gradient, in: .circle)
            .accessibilityHidden(true)
    }
}
