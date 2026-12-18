import ExpenseCore
import SwiftUI
/// The top of the picker: the amount in a large rounded font, the merchant, and the card. A linked
/// card is a capsule in the card's color (requirement 10.2); without one, a "Choose card" menu lists
/// the registered cards (requirement 10.3).
struct PaymentHeaderView: View {
    let content: CategoryPickerContent
    let onSelectCard: (UUID) -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 60
    var body: some View {
        VStack(spacing: 8) {
            amount
            merchant
            card
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        // A real container, so the identifiers of the amount, merchant and card are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("picker.header")
    }
    @ViewBuilder
    private var amount: some View {
        switch content.amount {
        case .formatted(let text):
            Text(verbatim: text)
                .font(.system(size: amountSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityIdentifier("picker.amount")
        case .needsReview:
            Text("capture.amount.needsReview")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("picker.amount")
        }
    }
    @ViewBuilder
    private var merchant: some View {
        switch content.merchant {
        case .named(let name):
            Text(verbatim: name)
                .font(.title3.weight(.medium))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("picker.merchant")
        case .unknown:
            Text("capture.merchant.unknown")
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("picker.merchant")
        }
    }
    @ViewBuilder
    private var card: some View {
        switch content.card {
        case .linked(let card):
            CardCapsuleView(card: card)
        case .missing(let choices):
            ChooseCardMenu(choices: choices, onSelect: onSelectCard)
        }
    }
}
/// The card's display name on a capsule tinted with the card's color. The name stays in the
/// primary color, so every card color keeps readable text in light and dark mode.
struct CardCapsuleView: View {
    let card: CardSnapshot
    var body: some View {
        let color = CategoryStyle.color(for: card.colorToken)
        Label {
            Text(verbatim: card.displayName)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
        } icon: {
            Image(systemName: CardStyle.symbolName)
                .foregroundStyle(color)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(color.opacity(0.2), in: .capsule)
        .overlay { Capsule().strokeBorder(color.opacity(0.6), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.displayName)
        .accessibilityIdentifier("picker.card")
    }
}
/// A native menu of the registered cards, shown while the payment has no card.
struct ChooseCardMenu: View {
    let choices: [CardSnapshot]
    let onSelect: (UUID) -> Void
    var body: some View {
        Menu {
            ForEach(choices) { card in
                Button {
                    onSelect(card.id)
                } label: {
                    Label(card.displayName, systemImage: CardStyle.symbolName)
                }
                .accessibilityIdentifier("picker.card.choice.\(card.id.uuidString)")
            }
        } label: {
            Label("picker.card.choose", systemImage: "creditcard")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: .capsule)
                .overlay { Capsule().strokeBorder(.separator, lineWidth: 0.5) }
        }
        // With no registered card there is nothing to pick; the menu is shown but inert.
        .disabled(choices.isEmpty)
        .accessibilityIdentifier("picker.card.choose")
    }
}
