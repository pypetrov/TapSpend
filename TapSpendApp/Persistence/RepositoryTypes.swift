import ExpenseCore
import Foundation

/// The raw text fields the "Log Apple Pay Payment" action receives from Shortcuts.
struct CapturedPaymentInput: Sendable, Equatable {
    var amount: String?
    var merchant: String?
    var cardName: String?
    var walletLabel: String?

    init(amount: String? = nil, merchant: String? = nil, cardName: String? = nil, walletLabel: String? = nil) {
        self.amount = amount
        self.merchant = merchant
        self.cardName = cardName
        self.walletLabel = walletLabel
    }
}

/// The result of a capture: the stored pending payment, whether a card was registered for it, and
/// how much of the payment the automation delivered.
struct CaptureReceipt: Sendable, Equatable {
    let expense: ExpenseSnapshot
    let registeredNewCard: Bool
    let completeness: CaptureCompleteness
}

/// What the user entered when adding or editing an expense by hand (requirement 12).
struct ExpenseDraft: Sendable, Equatable {
    var id: UUID?
    var money: Money?
    var merchant: String?
    var cardID: UUID?
    var categoryID: UUID?
    var paymentDate: Date
    var note: String?

    init(id: UUID? = nil, money: Money? = nil, merchant: String? = nil, cardID: UUID? = nil,
         categoryID: UUID? = nil, paymentDate: Date, note: String? = nil) {
        self.id = id
        self.money = money
        self.merchant = merchant
        self.cardID = cardID
        self.categoryID = categoryID
        self.paymentDate = paymentDate
        self.note = note
    }
}

/// Which expenses to load.
struct ExpenseQuery: Sendable, Equatable {
    var interval: DateInterval?
    var cardID: UUID?
    var categoryID: UUID?
    var pendingOnly = false

    init(interval: DateInterval? = nil, cardID: UUID? = nil, categoryID: UUID? = nil, pendingOnly: Bool = false) {
        self.interval = interval
        self.cardID = cardID
        self.categoryID = categoryID
        self.pendingOnly = pendingOnly
    }
}

enum RepositoryError: Error, Equatable {
    case notFound
    case alreadyExists
    /// A manual expense needs an amount greater than zero (requirement 12.3).
    case invalidAmount
    /// A manual expense needs a category (requirement 12.4).
    case categoryRequired
    case categoryNotActive
    case category(CategoryLibraryError)
    case card(CardRegistryError)
    case quickSet(QuickSetError)
}

/// One detail the user supplies for a payment whose capture lacked it.
enum PendingPaymentEdit: Sendable, Equatable {
    /// The amount the capture could not read or did not receive. Must be greater than zero.
    case amount(Money)
    /// A registered card, for a payment captured without one or with one that was since removed.
    case card(UUID)
}
