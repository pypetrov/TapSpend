import CoreData
import Foundation
/// The alias half of the repair pass (requirement 24.1): every card has at least one alias record
/// and no alias record points at a card that no longer exists.
extension StoreRepair {
    /// Gives each card without an alias one alias, copied from the card's own Wallet name and
    /// matching key, and deletes alias records whose card is gone. This is what turns a store
    /// migrated from model version 1 into one the alias matching can read. Running it again changes nothing.
    static func repairCardAliases(in context: NSManagedObjectContext, report: inout RepairReport) throws {
        let cards = try StoreFetch.all(PersistenceModel.Entity.card, in: context)
        let aliases = try StoreFetch.all(PersistenceModel.Entity.cardAlias, in: context)
        let cardIDs = Set(cards.compactMap { $0.uuid("id") })
        var cardIDsWithAlias = Set<UUID>()
        for alias in aliases {
            if let cardID = alias.uuid("cardID"), cardIDs.contains(cardID) {
                cardIDsWithAlias.insert(cardID)
            } else {
                context.delete(alias)
                report.removedOrphanAliases += 1
            }
        }
        for card in cards {
            guard let id = card.uuid("id"), !cardIDsWithAlias.contains(id),
                  let walletName = card.string("walletName"), let key = card.string("normalizedWalletName") else { continue }
            _ = StoreFetch.insert(PersistenceModel.Entity.cardAlias, in: context, values: [
                "id": UUID(), "cardID": id, "walletName": walletName, "normalizedWalletName": key,
                "createdAt": card.date("createdAt") ?? Date(timeIntervalSince1970: 0),
            ])
            report.backfilledAliases += 1
        }
    }
}
