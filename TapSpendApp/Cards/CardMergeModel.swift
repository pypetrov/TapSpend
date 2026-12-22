import ExpenseCore
import Foundation
import Observation

/// Merges one card (the source) into another (the target): the choice of target and the confirmation
/// that states what moves (requirement 24.7). The store carries the merge out in one transaction.
@MainActor
@Observable
final class CardMergeModel {
    enum Phase: Equatable {
        case loading
        case ready
        case loadFailed
    }

    let sourceID: UUID
    private(set) var phase: Phase = .loading
    /// The card being merged away, as stored when the screen loaded.
    private(set) var source: CardSnapshot?
    /// Every other card, by display name.
    private(set) var targets: [CardSnapshot] = []
    private(set) var paymentCount = 0
    private(set) var isMerging = false
    /// Why the last merge failed.
    private(set) var issue: CardIssue?
    @ObservationIgnored private let store: any CardManaging

    init(store: any CardManaging, sourceID: UUID) {
        self.store = store
        self.sourceID = sourceID
    }

    func load() async {
        do {
            let cards = try await store.cards()
            let counts = try await store.cardPaymentCounts()
            source = cards.first { $0.id == sourceID }
            if source == nil { issue = .notFound }
            paymentCount = counts[sourceID] ?? 0
            targets = cards.filter { $0.id != sourceID }.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
            phase = .ready
        } catch {
            phase = .loadFailed
        }
    }

    /// What the confirmation says moves to `target`: the source's payments and Wallet names.
    func confirmationMessage(for target: CardSnapshot) -> String {
        CardText.mergeMessage(
            paymentCount: paymentCount,
            walletNames: source?.aliases.map(\.walletName) ?? [],
            targetName: target.displayName)
    }

    /// Merges into `target`. Returns true when it is stored; false leaves the screen open with a message.
    func merge(into target: CardSnapshot) async -> Bool {
        guard !isMerging else { return false }
        isMerging = true
        issue = nil
        defer { isMerging = false }
        do {
            try await store.mergeCard(sourceID, into: target.id, at: Date())
            return true
        } catch {
            issue = CardIssue(error)
            return false
        }
    }
}
