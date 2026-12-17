import ExpenseCore
import Foundation
import Testing

@testable import TapSpend

/// Requirements 5.1, 5.2, 5.4 and 5.5: the guide's instructions, opening Shortcuts and the setup
/// state that follows a capture.
@MainActor
@Suite("Automation guide")
struct AutomationGuideTests {
    // MARK: - Instructions

    @Test func theGuideListsTheSixInstructionsInTheOrderTheyArePerformed() {
        #expect(AutomationGuideStep.allCases == [
            .newAutomation, .transaction, .cards, .action, .mapping, .runImmediately,
        ])
        #expect(AutomationGuideStep.allCases.map(\.number) == [1, 2, 3, 4, 5, 6])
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
