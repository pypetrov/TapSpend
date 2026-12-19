import ExpenseCore
import Foundation
@testable import TapSpend

/// The success haptic, recorded in place of the device's. One instance can serve several pickers,
/// to count the haptics of a whole flow.
@MainActor
final class RecordingHaptics: HapticFeedback {
    private(set) var count = 0
    func success() { count += 1 }
}

/// One opening of the category picker over a `CaptureRig`: the route opened on the router, a model
/// and a completion wired the way `CategoryPickerScreen` and the shell wire them (the router closes
/// the picker, the session refreshes Home and offers Undo). Tests drive it with the user's actions.
@MainActor
final class PickerFlow {
    let rig: CaptureRig
    let payment: ExpenseSnapshot
    let model: CategoryPickerModel
    let haptics: RecordingHaptics
    private(set) var closes = 0
    private var completion: PickerCompletion!

    /// Opens the picker for `payment` and waits until it has loaded.
    static func open(
        _ payment: ExpenseSnapshot, on rig: CaptureRig, haptics: RecordingHaptics = RecordingHaptics()
    ) async -> PickerFlow {
        let flow = PickerFlow(rig: rig, payment: payment, haptics: haptics)
        await rig.router.open(.categoryPicker(payment.id))
        await flow.model.retry()
        return flow
    }

    private init(rig: CaptureRig, payment: ExpenseSnapshot, haptics: RecordingHaptics) {
        self.rig = rig
        self.payment = payment
        self.haptics = haptics
        model = CategoryPickerModel(
            expenseID: payment.id,
            store: LiveCategoryPickerStore(dependencies: rig.dependencies),
            defaultCurrency: rig.dependencies.preferences.defaultCurrency
        )
        completion = PickerCompletion(
            haptics: haptics,
            dataDidChange: { [session = rig.session] in session.dataDidChange() },
            close: { [unowned self] in
                closes += 1
                rig.router.dismiss()
            },
            offerUndo: { [session = rig.session, repository = rig.dependencies.repository] snapshot in
                session.offerUndoOfDiscard(of: snapshot, using: repository)
            }
        )
    }

    /// Whether the router still shows this payment's picker.
    var isShowing: Bool { rig.router.presented == .categoryPicker(payment.id) }
    /// The tiles on screen, as built-in category keys' ids in order.
    var tileIDs: [UUID] { model.content?.tiles.map(\.id) ?? [] }
    /// The payment as stored now, or nil once it is deleted.
    var stored: ExpenseSnapshot? {
        get async { try? await rig.repository.expense(id: payment.id) }
    }

    /// Taps the tile of a built-in category, the way the screen does; returns the notice it would show.
    @discardableResult
    func tap(_ key: String) async -> PickerNotice? {
        completion.finish(await model.choose(CategoryCatalog.category(forKey: key)!.id))
    }
    /// Confirms Discard; returns the notice it would show.
    @discardableResult
    func discard() async -> PickerNotice? { completion.finishDiscard(await model.discard()) }
    func skip() { completion.skip() }
    func enterAmount(_ text: String) async -> CategoryPickerModel.EditResult { await model.setAmount(text) }
    func chooseCard(_ id: UUID) async -> CategoryPickerModel.EditResult { await model.selectCard(id) }
}
