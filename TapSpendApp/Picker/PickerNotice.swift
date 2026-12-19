import Foundation
/// A message the picker shows after a command did not file or save the payment. Pure mapping from
/// the model's results, so which outcome shows which message is tested without a screen.
enum PickerNotice: Equatable {
    /// A category was tapped while the payment still has no amount (requirement 10.15).
    case amountRequired
    case categoryUnavailable
    case saveFailed
    /// Nil when the outcome needs no message: success, a payment that is gone (the screen shows
    /// its own state for that) or a tap ignored while another save runs.
    init?(_ result: CategoryPickerModel.ChooseResult) {
        switch result {
        case .assigned, .expenseMissing, .ignored: return nil
        case .needsAmount: self = .amountRequired
        case .categoryUnavailable: self = .categoryUnavailable
        case .failed: self = .saveFailed
        }
    }
    /// An invalid amount is explained next to the amount field, so only a failed save has a notice.
    init?(_ result: CategoryPickerModel.EditResult) {
        switch result {
        case .failed: self = .saveFailed
        case .saved, .invalidAmount, .expenseMissing, .ignored: return nil
        }
    }
    /// A discard that failed keeps the picker open with the same message as a failed save.
    init?(_ result: CategoryPickerModel.DiscardResult) {
        switch result {
        case .failed: self = .saveFailed
        case .discarded, .expenseMissing, .ignored: return nil
        }
    }
    var message: String {
        switch self {
        case .amountRequired: String(localized: "picker.notice.amountRequired")
        case .categoryUnavailable: String(localized: "picker.notice.categoryUnavailable")
        case .saveFailed: String(localized: "picker.notice.saveFailed")
        }
    }
}
