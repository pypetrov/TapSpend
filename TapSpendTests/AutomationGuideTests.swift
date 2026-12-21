import ExpenseCore
import Foundation
import Testing

@testable import TapSpend

/// Requirements 5.2, 5.6 and 22.3 to 22.7: the guide's eight steps and notes, opening Shortcuts and the
/// setup state that follows a capture.
@MainActor
@Suite("Automation guide")
struct AutomationGuideTests {
    // MARK: - Instructions
    @Test func theGuideListsTheEightConfirmedStepsInTheOrderTheyArePerformed() {
        #expect(AutomationGuideStep.allCases == [
            .automation, .newShortcut, .action, .amount, .merchant, .cardName, .walletLabel, .finish,
        ])
        #expect(AutomationGuideStep.allCases.map(\.number) == Array(1...8))
    }
    @Test func theGuideHasTheLibraryWarningAndTheProductNameAndFirstPaymentNotes() {
        #expect(AutomationGuideNote.allCases == [.libraryShortcut, .productName, .firstPayment])
        #expect(AutomationGuideNote.allCases.filter(\.isWarning) == [.libraryShortcut])
    }
    @Test func everyStepAndNoteHasItsWordsInTheStringCatalog() {
        let keys = AutomationGuideStep.allCases.flatMap { [$0.titleKey, $0.detailKey] }
            + AutomationGuideNote.allCases.map(\.textKey)
            + ["automation.note.sameName.title", "automation.note.sameName.detail"]
        for key in keys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && !value.isEmpty, "\(key) is not in the String Catalog")
        }
    }
    @Test func theNotesStateWhatRequirements22_4To22_7Ask() {
        func text(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }
        #expect(text("automation.step.newShortcut.detail").contains("Create New Shortcut"))
        #expect(text(AutomationGuideNote.libraryShortcut.textKey).contains("existing shortcut"))
        #expect(text(AutomationGuideNote.productName.textKey).contains("Debit Mastercard"))
        #expect(text(AutomationGuideNote.firstPayment.textKey).contains("first payment"))
        #expect(text("automation.note.sameName.detail").contains("one automation per card"))
    }
    // MARK: - Opening Shortcuts

    @Test func openingShortcutsUsesTheShortcutsURLScheme() async {
        let recorder = URLRecorder(result: true)
        let model = AutomationGuideModel(launcher: recorder.launcher)

        await model.openShortcuts()

        #expect(recorder.urls == [URL(string: "shortcuts://")!])
        #expect(!model.openFailed)
    }

    @Test func aRefusedOpenIsReportedAndClearedByTheNextSuccess() async {
        let recorder = URLRecorder(result: false)
        let model = AutomationGuideModel(launcher: recorder.launcher)

        await model.openShortcuts()
        #expect(model.openFailed)

        recorder.result = true
        await model.openShortcuts()
        #expect(!model.openFailed)
    }

    // MARK: - Setup state after a capture

    @Test func theReminderGoesAwayAndTheTimestampAppearsAfterTheFirstCapture() async throws {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        defer { TestStore.destroy(controller) }
        let repository = CoreDataRepository(controller: controller, preferences: preferences)
        let captured = Date(timeIntervalSince1970: 1_800_000_000)

        #expect(preferences.automationSetup.needsSetupReminder)
        #expect(preferences.automationSetup.lastCaptureText() == nil)

        _ = try await repository.capture(
            CapturedPaymentInput(amount: "10.00", merchant: "Lidl", cardName: "UBB Visa"),
            at: captured, defaultCurrency: .eur
        )

        #expect(preferences.automationSetup == AutomationSetupState(lastCapture: captured))
        #expect(!preferences.automationSetup.needsSetupReminder)
        #expect(preferences.automationSetup.lastCaptureText() != nil)
    }
}

/// Records the URLs the guide asks to open and answers with a chosen result.
@MainActor
private final class URLRecorder {
    var result: Bool
    private(set) var urls: [URL] = []

    init(result: Bool) {
        self.result = result
    }

    var launcher: ShortcutsLauncher {
        ShortcutsLauncher { [self] url in
            urls.append(url)
            return result
        }
    }
}
