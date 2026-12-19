import ExpenseCore
import Foundation

extension AppSession {
    /// Offers Undo for a payment that was just discarded (requirements 10.13 and 10.14). Undo
    /// restores the payment through `repository`, which also puts the badge right, and tells the app
    /// its data changed so Home counts the payment again. A payment that is already back counts as restored.
    ///
    /// The payment's notification was removed when it was discarded and is not posted again: the payment
    /// is pending again and Home lists it (requirement 9.6).
    func offerUndoOfDiscard(of snapshot: ExpenseSnapshot, using repository: any ExpenseRepository) {
        undo.present(message: String(localized: "undo.discarded")) { [weak self] in
            do {
                try await repository.restore(snapshot)
            } catch RepositoryError.alreadyExists {
                // Nothing to restore.
            } catch {
                return false
            }
            self?.dataDidChange()
            return true
        }
    }
}
