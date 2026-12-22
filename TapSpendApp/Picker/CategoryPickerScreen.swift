import ExpenseCore
import SwiftUI
/// The full-screen category picker for one captured payment (requirements 9.7 and 10): a large
/// payment header, the quick-category tiles, the full list under "More categories", amount entry
/// when the amount is missing, and a warning for a possible duplicate.
///
/// Choosing a category hands the result to `PickerCompletion`, which gives the haptic, refreshes the
/// app's data and closes the picker.
///
/// Skip closes the picker with the payment still pending. Discard asks first, then deletes the payment
/// and closes the picker; the app offers Undo from there (`UndoCenter`).
struct CategoryPickerScreen: View {
    @State private var model: CategoryPickerModel
    /// Closes the picker (the router's `dismiss`). Also used for a payment that no longer exists.
    let onClose: () -> Void
    @State private var completion: PickerCompletion
    @State private var notice: PickerNotice?
    /// Debug-only text for the UI tests; see `pickerChoiceDiagnostics`.
    @State private var choiceReport = PickerChoiceReport()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// `onDataChanged` tells the app that expenses changed, so Home reloads its pending count.
    /// `onDiscarded` receives the deleted payment, so the app can offer Undo.
    init(
        expenseID: UUID, dependencies: AppDependencies,
        haptics: any HapticFeedback = SystemHaptics(),
        onDataChanged: @escaping () -> Void, onClose: @escaping () -> Void,
        onDiscarded: @escaping (ExpenseSnapshot) -> Void = { _ in }
    ) {
        _model = State(initialValue: CategoryPickerModel(
            expenseID: expenseID,
            store: LiveCategoryPickerStore(dependencies: dependencies),
            defaultCurrency: dependencies.preferences.defaultCurrency
        ))
        self.onClose = onClose
        _completion = State(initialValue: PickerCompletion(
            haptics: haptics, dataDidChange: onDataChanged, close: onClose, offerUndo: onDiscarded))
    }
    var body: some View {
        Group {
            switch model.state {
            case .loading: loading
            case .ready(let content): ready(content)
            case .expenseMissing: expenseMissing
            case .failed: failed
            }
        }
        .background { PickerBackground(content: model.content) }
        // A real container, so the identifiers inside the picker are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("destination.categoryPicker")
        .pickerChoiceDiagnostics(choiceReport)
        .task { await model.observe() }
    }
    // MARK: - Ready
    private func ready(_ content: CategoryPickerContent) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                PaymentHeaderView(content: content) { cardID in
                    Task { notice = PickerNotice(await model.selectCard(cardID)) }
                }
                if content.needsAmount {
                    AmountEntryView(isRequired: notice == .amountRequired, walletText: content.unreadableAmountText) { text in
                        let result = await model.setAmount(text)
                        notice = PickerNotice(result)
                        return result
                    }
                }
                if let notice, notice != .amountRequired { noticeBanner(notice) }
                tileGrid(content)
                MoreCategoriesSection(
                    categories: content.moreCategories, chosenID: content.assignedCategoryID, onChoose: { choose($0) }
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(content) }
    }
    private func tileGrid(_ content: CategoryPickerContent) -> some View {
        let grid = PickerGridLayout(tileCount: content.tiles.count, isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
        return BalancedTileGrid(columns: grid.columns, spacing: 12) {
            ForEach(content.tiles) { tile in
                PickerTileView(
                    tile: tile,
                    isChosen: tile.id == content.assignedCategoryID,
                    stacksIconAboveName: grid.stacksIconAboveName
                ) { choose(tile.id) }
            }
        }
        // Room for the Suggested badge that straddles the first row's top edge.
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("picker.tiles")
    }
    private func noticeBanner(_ notice: PickerNotice) -> some View {
        PickerBanner(systemImage: "exclamationmark.circle.fill", tint: .red) {
            Text(notice.message).font(.subheadline.weight(.medium))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("picker.notice")
    }
    /// Pinned under the content on a bar material: the duplicate warning above Skip and Discard, so the
    /// warning sits next to Discard (requirement 10.16).
    private func bottomBar(_ content: CategoryPickerContent) -> some View {
        VStack(spacing: 12) {
            if content.isPossibleDuplicate { DuplicateWarningBanner() }
            PickerActionBar(isDisabled: model.isSaving, onSkip: { completion.skip() }, onDiscard: discard)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
    private func discard() {
        Task { notice = completion.finishDiscard(await model.discard()) }
    }
    private func choose(_ categoryID: UUID) {
        Task {
            choiceReport.choosing()
            let result = await model.choose(categoryID)
            choiceReport.chose(result)
            notice = completion.finish(result)
            choiceReport.completionRan()
        }
    }
    // MARK: - Other states
    private var loading: some View {
        ProgressView { Text("picker.loading") }
            .controlSize(.large)
            .accessibilityIdentifier("picker.loading")
    }
    private var expenseMissing: some View {
        ContentUnavailableView {
            Label("picker.missing.title", systemImage: "questionmark.folder")
        } description: {
            Text("picker.missing.detail")
        } actions: {
            Button("picker.missing.close", action: onClose)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("picker.missing.close")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("picker.missing")
    }
    private var failed: some View {
        ContentUnavailableView {
            Label("picker.failed.title", systemImage: "exclamationmark.triangle")
        } description: {
            Text("picker.failed.detail")
        } actions: {
            Button("picker.failed.retry") { Task { await model.retry() } }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("picker.retry")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("picker.failed")
    }
}
/// A soft wash of the card's color fading into the system background, so the materials on top have
/// something to pick up. The accent color stands in while the payment has no card.
private struct PickerBackground: View {
    let content: CategoryPickerContent?
    private var tint: Color {
        if case .linked(let card)? = content?.card { return CategoryStyle.color(for: card.colorToken) }
        return .accentColor
    }
    var body: some View {
        LinearGradient(
            colors: [tint.opacity(0.3), Color(.systemBackground)],
            startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5)
        )
        .background(Color(.systemBackground))
        .ignoresSafeArea()
    }
}
