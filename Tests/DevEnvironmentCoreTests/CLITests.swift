import Foundation
import Testing
@testable import DevEnvironmentCore

@Suite("DevEnvironmentCLI")
struct CLITests {
    private func scratchDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cli-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func run(_ arguments: [String], now: Date = t0) -> (status: Int32, out: [String], err: [String]) {
        nonisolated(unsafe) var out: [String] = []
        nonisolated(unsafe) var err: [String] = []
        let status = DevEnvironmentCLI.run(arguments: arguments, now: now, output: { out.append($0) }, error: { err.append($0) })
        return (status, out, err)
    }

    @Test func recordCreatesTheManifestAndDefaultsRetentionSafely() throws {
        let dir = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent(".dev-env/manifest.tsv").path

        #expect(run(["record", path, "--kind", "swiftToolchain", "--id", "6.4.3", "--origin", "addedByProject"]).status == 0)
        #expect(run(["record", path, "--kind", "githubCLI", "--id", "gh", "--origin", "addedByProject"]).status == 0)
        #expect(run(["record", path, "--kind", "usbmuxd", "--id", "usbmuxd", "--origin", "preExisting"]).status == 0)

        let manifest = try EnvironmentManifest.parse(String(contentsOfFile: path, encoding: .utf8))
        #expect(manifest.item(for: .init(kind: .swiftToolchain, identifier: "6.4.3"))?.retention == .removable)
        #expect(manifest.item(for: .init(kind: .githubCLI, identifier: "gh"))?.retention == .protected)
        #expect(manifest.item(for: .init(kind: .usbmuxd, identifier: "usbmuxd"))?.retention == .protected)
    }

    @Test func recordRefusesToMarkProtectedKindsRemovable() throws {
        let dir = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("manifest.tsv").path
        let result = run(["record", path, "--kind", "xtool", "--id", "1.24.0", "--origin", "addedByProject", "--retention", "removable"])
        #expect(result.status == 1)
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test func rerunningRecordNeverChangesOrigin() throws {
        let dir = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("manifest.tsv").path
        _ = run(["record", path, "--kind", "swiftly", "--id", "1.2.0", "--origin", "addedByProject"])
        _ = run(["record", path, "--kind", "swiftly", "--id", "1.2.0", "--origin", "preExisting"], now: t1)
        let manifest = try EnvironmentManifest.parse(String(contentsOfFile: path, encoding: .utf8))
        #expect(manifest.items.count == 1)
        #expect(manifest.items[0].origin == .addedByProject)
    }

    @Test func planIsADryRunAndStopsWhenTheKitIsIncomplete() throws {
        let dir = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("manifest.tsv").path
        _ = run(["record", path, "--kind", "swiftToolchain", "--id", "6.4.3", "--origin", "addedByProject"])
        let before = try String(contentsOfFile: path, encoding: .utf8)

        let emptyKit = dir.appendingPathComponent("install-kit")
        try FileManager.default.createDirectory(at: emptyKit, withIntermediateDirectories: true)
        let blocked = run(["plan", path, "--kit", emptyKit.path])
        #expect(blocked.status == 2)
        #expect(blocked.out.isEmpty)

        for name in ["xtool", "TapSpend-unsigned.ipa", "install-on-iphone.sh"] {
            #expect(FileManager.default.createFile(atPath: emptyKit.appendingPathComponent(name).path, contents: Data()))
        }
        let ok = run(["plan", path, "--kit", emptyKit.path, "--porcelain"])
        #expect(ok.status == 0)
        #expect(ok.out == ["REMOVE\tswiftToolchain\t6.4.3\t"])
        #expect(try String(contentsOfFile: path, encoding: .utf8) == before)
    }

    @Test func usageErrorsExitWithOne() {
        #expect(run([]).status == 1)
        #expect(run(["frobnicate"]).status == 1)
        #expect(run(["validate"]).status == 1)
    }
}
