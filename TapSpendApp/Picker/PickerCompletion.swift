import ExpenseCore
import Foundation
/// What happens after the picker's model reports how a `choose` ended (requirements 10.4 to 10.6, 12.7).
///
/// A successful assignment gives the success haptic, tells the app its data changed (so the Home
/// pending count reloads) and closes the picker. A payment that no longer exists closes the picker
/// too, which shows Home (requirement 9.5). Every other result keeps the picker open with a notice.
/// Once the picker has closed, later results are ignored, so a late second tap cannot give feedback
/// or close twice.
///
/// Skip closes the picker and changes nothing, so the payment stays pending with its notification
/// (requirement 10.11). A discard closes the picker, refreshes the app's data and hands the deleted
/// payment on so Undo can be offered (requirements 10.12 and 10.13).
@MainActor
final class PickerCompletion {
    private let haptics: any HapticFeedback
    private let dataDidChange: () -> Void
    private let close: () -> Void
    private let offerUndo: (ExpenseSnapshot) -> Void
    private var isClosed = false
    init(
        haptics: any HapticFeedback, dataDidChange: @escaping () -> Void, close: @escaping () -> Void,
        offerUndo: @escaping (ExpenseSnapshot) -> Void = { _ in }
    ) {
        self.haptics = haptics
        self.dataDidChange = dataDidChange
        self.close = close
        self.offerUndo = offerUndo
    }
    /// Acts on `result` and returns the notice to show, if the picker stays open with one.
    @discardableResult
    func finish(_ result: CategoryPickerModel.ChooseResult) -> PickerNotice? {
        guard !isClosed else { return nil }
        switch result {
        case .assigned:
            haptics.success()
            closePicker()
        case .expenseMissing:
            closePicker()
        case .needsAmount, .categoryUnavailable, .failed, .ignored:
            break
        }
        return PickerNotice(result)
    }
    /// Acts on the end of a discard and returns the notice to show, if the picker stays open with one.
    @discardableResult
    func finishDiscard(_ result: CategoryPickerModel.DiscardResult) -> PickerNotice? {
        guard !isClosed else { return nil }
        switch result {
        case .discarded(let snapshot):
            closePicker()
            offerUndo(snapshot)
        case .expenseMissing:
            closePicker()
        case .failed, .ignored:
            break
        }
        return PickerNotice(result)
    }
    /// Closes the picker and leaves the payment as it is, pending (requirement 10.11).
    func skip() {
        guard !isClosed else { return }
        isClosed = true
        close()
    }
    private func closePicker() {
        isClosed = true
        dataDidChange()
        close()
    }
}
