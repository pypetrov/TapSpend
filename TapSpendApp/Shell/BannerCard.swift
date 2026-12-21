import SwiftUI
extension View {
    /// The card behind a Home banner: padding, a full-width material and rounded corners. The setup
    /// reminder, the empty-capture warning and the reinstall reminder share it.
    func bannerCard() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}
