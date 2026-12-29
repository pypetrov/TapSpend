import SwiftUI
import UniformTypeIdentifiers

/// Create backup, Restore from backup and Export payments, with the date of the last saved backup (36.1, 36.16).
/// Files go only through the system exporter and importer (36.15).
struct BackupSection: View {
    @Bindable var model: BackupModel

    var body: some View {
        Section {
            Button { Task { await model.createBackup() } } label: {
                Label("data.backup.create", systemImage: "square.and.arrow.down.on.square")
            }
            .accessibilityIdentifier("data.backup.create")
            Button { model.isImporting = true } label: {
                Label("data.backup.restore", systemImage: "arrow.counterclockwise")
            }
            .accessibilityIdentifier("data.backup.restore")
            Button { Task { await model.exportPayments() } } label: {
                Label("data.backup.export", systemImage: "tablecells")
            }
            .accessibilityIdentifier("data.backup.export")
            #if DEBUG
            if let fixture = UITestLaunch.backupFixture, let data = BackupFixture.data(fixture) {
                Button { Task { await model.read(data) } } label: { Text(verbatim: "Restore test file (\(fixture))") }
                    .accessibilityIdentifier("data.backup.fixture")
            }
            #endif
        } header: {
            Text("data.section.backup")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let message = model.message {
                    Text(verbatim: message.text)
                        .textRole(.hint, level: message.isFailure ? .error : .primary)
                        .accessibilityIdentifier("data.backup.message")
                }
                Group {
                    if let date = model.lastBackupAt {
                        Text(verbatim: DataText.lastBackup(date))
                    } else {
                        Text("data.backup.never")
                    }
                }
                .accessibilityIdentifier("data.backup.last")
                Text("data.backup.footer")
            }
        }
        .disabled(model.isWorking)
        .fileExporter(
            isPresented: Binding(get: { model.exporting != nil }, set: { if !$0 { model.exporting = nil } }),
            document: model.exporting.map(ExportFileDocument.init),
            contentType: model.exporting?.contentType ?? .json,
            defaultFilename: model.exporting?.defaultName
        ) { result in
            // A cancelled save arrives as `userCancelled`: nothing was written and nothing is reported.
            switch result {
            case .success: model.exportFinished(saved: true)
            case .failure(let error as CocoaError) where error.code == .userCancelled: model.exportFinished(saved: false)
            case .failure: model.exportFailed()
            }
        }
        .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { Task { await model.imported(url) } }
        }
        .confirmationDialog(
            Text("data.restore.confirm.title"),
            isPresented: Binding(get: { model.pendingRestore != nil }, set: { if !$0 { model.pendingRestore = nil } }),
            titleVisibility: .visible,
            presenting: model.pendingRestore
        ) { pending in
            Button("data.restore.confirm", role: .destructive) { Task { await model.confirmRestore(pending) } }
                .accessibilityIdentifier("data.restore.confirm")
            Button("data.delete.cancel", role: .cancel) {}
        } message: { pending in
            Text(verbatim: pending.message)
        }
    }
}

/// The exporter's view of an `ExportFile`. Reading is never offered: files come in through the importer.
struct ExportFileDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
    let file: ExportFile

    init(_ file: ExportFile) { self.file = file }

    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: file.data)
    }
}

extension BackupMessage {
    var isFailure: Bool {
        if case .failure = self { return true }
        return false
    }
}
