import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 36.1, 36.4 to 36.7, 36.13 and 36.16 through the Backup section's model, on a real store.
@MainActor
@Suite("Backup model")
struct BackupModelTests {
    private final class Counter: @unchecked Sendable { var value = 0 }
    /// Not isolated to the main actor, so the Sendable clock closure can read it.
    nonisolated private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func withModel(_ body: (CaptureRig, BackupModel, Counter) async throws -> Void) async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let counter = Counter()
        let model = BackupModel(coordinator: try #require(rig.dependencies.destructive), preferences: rig.preferences,
                                now: { Self.now }, timeZone: TimeZone(identifier: "Europe/Sofia")!, appVersion: "1.0 (test)",
                                onChange: { counter.value += 1 })
        try await body(rig, model, counter)
    }

    @Test func aSavedBackupIsAValidFileAndRecordsItsDate() async throws {
        try await withModel { rig, model, _ in
            _ = try await rig.log(amount: "12.50", merchant: "Lidl")
            #expect(model.lastBackupAt == nil)
            await model.createBackup()
            let file = try #require(model.exporting)
            #expect(file.contentType == .json && file.defaultName == "TapSpend-backup-2027-01-15")
            let document = try BackupCodec().decodeAndValidate(file.data).get()
            #expect(document.expenses.count == 1 && document.appVersion == "1.0 (test)")
            // Cancelling keeps the old date; saving records the new one (36.16).
            model.exportFinished(saved: false)
            #expect(model.lastBackupAt == nil && rig.preferences.lastBackupAt == nil)
            await model.createBackup()
            model.exportFinished(saved: true)
            #expect(model.lastBackupAt == Self.now && rig.preferences.lastBackupAt == Self.now)
            #expect(model.message == .success("Backup saved"))
        }
    }

    @Test func theCSVExportHoldsEveryPayment() async throws {
        try await withModel { rig, model, _ in
            _ = try await rig.log(amount: "12.50", merchant: "Lidl, Sofia", cardName: "Revolut Visa")
            await model.exportPayments()
            let file = try #require(model.exporting)
            #expect(file.contentType == .commaSeparatedText && file.defaultName == "TapSpend-payments-2027-01-15")
            let text = try #require(String(data: file.data, encoding: .utf8))
            let lines = text.components(separatedBy: "\r\n")
            #expect(lines.first == CSVExporter.header.joined(separator: ","))
            #expect(lines.count == 3 && lines[1].contains(",12.5,EUR,\"Lidl, Sofia\",,Revolut Visa,,automated,yes"))
            model.exportFinished(saved: true)
            // An export is not a backup.
            #expect(model.lastBackupAt == nil && model.message == .success("Payments exported"))
        }
    }

    @Test func anInvalidOrNewerFileIsRefusedWithItsReasonAndChangesNothing() async throws {
        try await withModel { rig, model, counter in
            _ = try await rig.log(amount: "1.00")
            await model.read(Data("not a backup".utf8))
            #expect(model.message == .failure("This file is not a TapSpend backup, or it is damaged."))
            await model.read(Data(#"{"formatVersion": 99}"#.utf8))
            #expect(model.message == .failure("A newer version of TapSpend made this backup. Install the latest build, then try again."))
            let pendingCount = try await rig.pending().count
            #expect(model.pendingRestore == nil && counter.value == 0 && pendingCount == 1)
        }
    }

    @Test func aValidFileAsksWithBothCountsAndRestoresOnlyWhenConfirmed() async throws {
        try await withModel { rig, model, counter in
            let destructive = try #require(rig.dependencies.destructive)
            let file = try BackupCodec().encode(try await destructive.snapshotAll(at: Self.now, appVersion: "old"))
            _ = try await rig.log(amount: "1.00", cardName: "Revolut Visa")
            _ = try await rig.log(amount: "2.00", cardName: "Debit Mastercard")
            await model.read(file)
            let pending = try #require(model.pendingRestore)
            #expect(pending.message == "This replaces 2 payments and 2 cards on this iPhone with 0 payments and 0 cards from the backup.")
            // Nothing has changed before the confirmation.
            let before = try await rig.pending().count
            #expect(before == 2 && counter.value == 0)
            // As the dialog does: closing it clears the pending file before the confirmed action runs.
            model.pendingRestore = nil
            await model.confirmRestore(pending)
            let after = try await rig.pending().count
            #expect(after == 0 && counter.value == 1)
            #expect(model.message == .success("Backup restored") && model.pendingRestore == nil)
        }
    }
}
