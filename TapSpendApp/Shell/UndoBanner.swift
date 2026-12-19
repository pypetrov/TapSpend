import SwiftUI

/// The bar at the bottom of Home that offers Undo while `center` has an offer on screen.
struct UndoBanner: View {
    let center: UndoCenter

    var body: some View {
        Group {
            if let offer = center.offer {
                HStack(spacing: 12) {
                    Text(offer.message)
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("undo.message")
                    Button("undo.action") { Task { await center.undo() } }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("undo.action")
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                // A real container, so the identifiers inside the banner are kept.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("undo.banner")
            }
        }
        .animation(.default, value: center.offer?.id)
    }
}
