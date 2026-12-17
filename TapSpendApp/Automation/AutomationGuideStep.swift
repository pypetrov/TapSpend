import SwiftUI

/// The instructions for the Wallet Transaction automation, in the order the user performs them
/// (requirement 5.1). They follow the flow confirmed on a real iPhone: Automation tab, Wallet
/// Transaction, cards, the TapSpend action, field mapping, Run Immediately.
enum AutomationGuideStep: String, CaseIterable, Identifiable {
    case newAutomation
    case transaction
    case cards
    case action
    case mapping
    case runImmediately

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .newAutomation: "automation.step.newAutomation.title"
        case .transaction: "automation.step.transaction.title"
        case .cards: "automation.step.cards.title"
        case .action: "automation.step.action.title"
        case .mapping: "automation.step.mapping.title"
        case .runImmediately: "automation.step.runImmediately.title"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .newAutomation: "automation.step.newAutomation.detail"
        case .transaction: "automation.step.transaction.detail"
        case .cards: "automation.step.cards.detail"
        case .action: "automation.step.action.detail"
        case .mapping: "automation.step.mapping.detail"
        case .runImmediately: "automation.step.runImmediately.detail"
        }
    }

    /// Position starting at 1.
    var number: Int { Self.allCases.firstIndex(of: self).map { $0 + 1 } ?? 0 }
}
