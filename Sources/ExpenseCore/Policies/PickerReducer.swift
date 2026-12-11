import Foundation

public struct PickerState: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable { case categorized, skipped, discarded }
    public enum Phase: Equatable, Sendable {
        case choosing
        case showingAllCategories
        case finished(Outcome)
    }

    public var categoryID: UUID?
    public var cardID: UUID?
    public var money: Money?
    public var phase: Phase

    public init(categoryID: UUID? = nil, cardID: UUID? = nil, money: Money? = nil, phase: Phase = .choosing) {
        self.categoryID = categoryID
        self.cardID = cardID
        self.money = money
        self.phase = phase
    }
}

public enum PickerAction: Equatable, Sendable {
    case choose(UUID)
    case showAllCategories
    case hideAllCategories
    case skip
    case discard
    case undoDiscard
    case selectCard(UUID)
    case setAmount(Money)
}

/// The category picker's rules as a pure function. Only `.choose` can set a category, and only
/// when the payment has an amount and the category is active (requirements 10.9 and 10.15).
public enum PickerReducer {
    public static func reduce(_ state: PickerState, _ action: PickerAction, activeCategoryIDs: Set<UUID>) -> PickerState {
        var next = state
        switch action {
        case .choose(let categoryID):
            guard isOpen(state), state.money != nil, activeCategoryIDs.contains(categoryID) else { return state }
            next.categoryID = categoryID
            next.phase = .finished(.categorized)
        case .showAllCategories:
            guard state.phase == .choosing else { return state }
            next.phase = .showingAllCategories
        case .hideAllCategories:
            guard state.phase == .showingAllCategories else { return state }
            next.phase = .choosing
        case .skip:
            guard isOpen(state) else { return state }
            next.phase = .finished(.skipped)
        case .discard:
            guard isOpen(state) else { return state }
            next.phase = .finished(.discarded)
        case .undoDiscard:
            guard state.phase == .finished(.discarded) else { return state }
            next.phase = .choosing
        case .selectCard(let cardID):
            guard isOpen(state) else { return state }
            next.cardID = cardID
        case .setAmount(let money):
            guard isOpen(state) else { return state }
            next.money = money
        }
        return next
    }

    private static func isOpen(_ state: PickerState) -> Bool {
        switch state.phase {
        case .choosing, .showingAllCategories: return true
        case .finished: return false
        }
    }
}
