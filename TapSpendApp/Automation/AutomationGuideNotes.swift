import SwiftUI
/// The notes under the steps (requirements 22.4 to 22.6): the library-shortcut warning, how Wallet
/// names cards, and when a card first shows up in TapSpend. The same-name note is advanced and
/// collapsed (requirement 22.7); see `AutomationGuideAdvancedNote`.
enum AutomationGuideNote: String, CaseIterable, Identifiable {
    case libraryShortcut
    case productName
    case firstPayment
    var id: String { rawValue }
    var textKey: String { "automation.note.\(rawValue)" }
    var text: LocalizedStringKey { LocalizedStringKey(textKey) }
    var isWarning: Bool { self == .libraryShortcut }
    var symbol: String { isWarning ? "exclamationmark.triangle.fill" : "info.circle.fill" }
}
/// One note: a warning is orange, the others read as information. VoiceOver reads it as a single item.
struct AutomationGuideNoteRow: View {
    let note: AutomationGuideNote
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: note.symbol)
                .foregroundStyle(note.isWarning ? Color.orange : Color.accentColor)
                .accessibilityHidden(true)
            Text(note.text)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            (note.isWarning ? Color.orange : Color.secondary).opacity(0.12),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("automation.note.\(note.rawValue)")
    }
}
/// The collapsed note on telling apart two cards that Wallet gives the same name.
struct AutomationGuideAdvancedNote: View {
    @State private var isExpanded = false
    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            Text("automation.note.sameName.detail")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .accessibilityIdentifier("automation.note.sameName.detail")
        } label: {
            Text("automation.note.sameName.title")
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityIdentifier("automation.note.sameName")
    }
}
