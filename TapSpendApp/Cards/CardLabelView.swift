import ExpenseCore
import SwiftUI
/// A card's name with its colored card symbol, in the lists that show a payment. A payment with no
/// card shows `placeholder` ("No card") in secondary color, so what was not captured is named, not blank.
struct CardLabelView: View {
    let card: CapturePresentation.Card
    /// The words for a payment with no card.
    let placeholder: String
    /// The linked card's color token, or nil when the card is unknown.
    let colorToken: String?
    var body: some View {
        switch (card, colorToken) {
        case (.named(let name), let token?):
            Label {
                Text(verbatim: name).textRole(.rowDetail, level: .primary)
            } icon: {
                Image(systemName: CardStyle.symbolName).foregroundStyle(CategoryStyle.color(for: token))
            }
            .font(TextRole.rowDetail.font)
        case (.named(let name), nil):
            // A captured card name is primary, so "No card" at the secondary level reads as missing (37.9).
            Label(name, systemImage: CardStyle.symbolName)
                .textRole(.rowDetail, level: .primary)
        case (.none, _):
            Label(placeholder, systemImage: CardStyle.symbolName)
                .textRole(.rowDetail)
        }
    }
}
