import ExpenseCore
import Foundation
import Observation
import UniformTypeIdentifiers

/// A file the system exporter saves where the user chooses. Its bytes live only in memory, so nothing is left on
/// the iPhone when the exporter closes (36.15).
struct ExportFile: Sendable {
    let data: Data
    let contentType: UTType
    /// Without the extension; the exporter adds the one for `contentType`.
    let defaultName: String
}

/// The Backup section of Data management (requirement 36): Create backup, Restore from backup and Export payments.
/// A picked file is validated completely before anything is asked or changed (36.4); a valid one waits for the
/// confirmation that states both counts (36.7).
@MainActor
@Observable
final class BackupModel {
    /// A validated file waiting for the user's confirmation, with what it would replace.
    struct PendingRestore: Equatable {
        let document: BackupDocument
        let currentPayments: Int
        let currentCards: Int
        var message: String {
            DataText.restoreMessage(currentPayments: currentPayments, currentCards: currentCards,
                                    filePayments: document.expenses.count, fileCards: document.cards.count)
        }
    }

    private(set) var lastBackupAt: Date?
    /// The file the exporter is saving, while it is open.
    var exporting: ExportFile?
    var isImporting = false
    var pendingRestore: PendingRestore?
    /// What happened last, or what is wrong with a picked file (36.5, 36.6).
    private(set) var message: BackupMessage?
    private(set) var isWorking = false

    @ObservationIgnored private let coordinator: DestructiveActionCoordinator
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let timeZone: TimeZone
    @ObservationIgnored private let appVersion: String
    @ObservationIgnored private let onChange: @MainActor () -> Void
    @ObservationIgnored private let codec = BackupCodec()
    /// The kind of file the exporter is saving, to word the result.
    @ObservationIgnored private var exportingBackup = false

    init(coordinator: DestructiveActionCoordinator, preferences: AppPreferences, now: @escaping @Sendable () -> Date = { Date() },
         timeZone: TimeZone = .current, appVersion: String = AppVersion.text, onChange: @escaping @MainActor () -> Void = {}) {
        self.coordinator = coordinator
        self.preferences = preferences
        self.now = now
        self.timeZone = timeZone
        self.appVersion = appVersion
        self.onChange = onChange
        lastBackupAt = preferences.lastBackupAt
    }

    /// "TapSpend-backup-2026-12-29": the local date, so files sort by day in Files.
    private func fileName(_ kind: String) -> String {
        "TapSpend-\(kind)-" + now().formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    }

    /// Reads the store into a Backup_File and opens the exporter (36.2).
    func createBackup() async {
        await prepare(isBackup: true) { document in
            ExportFile(data: try self.codec.encode(document), contentType: .json, defaultName: self.fileName("backup"))
        }
    }

    /// Writes every payment as CSV and opens the exporter (36.13).
    func exportPayments() async {
        await prepare(isBackup: false) { document in
            let csv = CSVExporter().csv(
                expenses: document.expenses,
                categories: Dictionary(uniqueKeysWithValues: document.categories.map { ($0.id, $0.name) }),
                cards: Dictionary(uniqueKeysWithValues: document.cards.map { ($0.id, $0.displayName) }),
                timeZone: self.timeZone)
            return ExportFile(data: Data(csv.utf8), contentType: .commaSeparatedText, defaultName: self.fileName("payments"))
        }
    }

    private func prepare(isBackup: Bool, _ build: (BackupDocument) throws -> ExportFile) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let document = try await coordinator.snapshotAll(at: now(), appVersion: appVersion)
            exportingBackup = isBackup
            exporting = try build(document)
            message = nil
        } catch {
            message = .failure(Self.failureText(isBackup: isBackup))
        }
    }

    /// The exporter closed. Only a saved backup counts as the last backup; a cancelled one changes nothing (36.16).
    func exportFinished(saved: Bool) {
        exporting = nil
        guard saved else { return }
        if exportingBackup {
            let date = now()
            preferences.lastBackupAt = date
            lastBackupAt = date
            message = .success(String(localized: "data.backup.saved"))
        } else {
            message = .success(String(localized: "data.export.saved"))
        }
    }

    /// The exporter could not write the file; the store was only read, so nothing changed.
    func exportFailed() {
        exporting = nil
        message = .failure(Self.failureText(isBackup: exportingBackup))
    }

    private static func failureText(isBackup: Bool) -> String {
        isBackup ? String(localized: "data.backup.failed") : String(localized: "data.export.failed")
    }

    /// Validates a picked file and, if it is valid, asks for confirmation with both counts (36.4 to 36.7).
    func read(_ data: Data) async {
        switch codec.decodeAndValidate(data) {
        case .failure(let issue):
            pendingRestore = nil
            message = .failure(DataText.restoreIssue(issue))
        case .success(let document):
            let everything = DateInterval(start: .distantPast, end: .distantFuture)
            let payments = (try? await coordinator.countExpenses(in: everything)) ?? 0
            let cards = (try? await coordinator.snapshotAll(at: now(), appVersion: appVersion).cards.count) ?? 0
            message = nil
            pendingRestore = PendingRestore(document: document, currentPayments: payments, currentCards: cards)
        }
    }

    /// Reads the file the importer picked. Files outside the app's container are opened only for the read.
    func imported(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = .failure(DataText.restoreIssue(.unreadable))
            return
        }
        await read(data)
    }

    /// Replaces the data with the confirmed file (36.8). A failure keeps everything as it was and says so (36.10).
    /// The dialog passes the file it showed: closing the dialog clears `pendingRestore` before this runs.
    func confirmRestore(_ pending: PendingRestore) async {
        pendingRestore = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await coordinator.restore(pending.document, at: now())
            message = .success(String(localized: "data.restore.done"))
            onChange()
        } catch {
            message = .failure(String(localized: "data.restore.failed"))
        }
    }
}

/// The line under the Backup section: a result, or what went wrong.
enum BackupMessage: Equatable {
    case success(String)
    case failure(String)

    var text: String {
        switch self {
        case .success(let text), .failure(let text): text
        }
    }
}
