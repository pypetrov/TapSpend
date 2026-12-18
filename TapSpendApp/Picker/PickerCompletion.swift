import Foundation
/// What happens after the picker's model reports how a `choose` ended (requirements 10.4 to 10.6, 12.7).
///
/// A successful assignment gives the success haptic, tells the app its data changed (so the Home
/// pending count reloads) and closes the picker. A payment that no longer exists closes the picker
/// too, which shows Home (requirement 9.5). Every other result keeps the picker open with a notice.
/// Once the picker has closed, later results are ignored, so a late second tap cannot give feedback
/// or close twice. Skip, Discard and Undo (task 8.4) add their own finishing steps here.
@MainActor
final class PickerCompletion {
    private let haptics: any HapticFeedback
    private let dataDidChange: () -> Void
    private let close: () -> Void
    private var isClosed = false
    init(haptics: any HapticFeedback, dataDidChange: @escaping () -> Void, close: @escaping () -> Void) {
        self.haptics = haptics
        self.dataDidChange = dataDidChange
        self.close = close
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
    private func closePicker() {
        isClosed = true
        dataDidChange()
        close()
    }
}
