import Foundation
import Testing
@testable import DevEnvironmentCore

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let t1 = Date(timeIntervalSince1970: 1_800_003_600)

func item(
    _ kind: EnvironmentItemKind,
    _ id: String,
    _ origin: EnvironmentItemOrigin = .addedByProject,
    _ retention: EnvironmentItemRetention = .removable,
    at date: Date = t0,
    metadata: [String: String] = [:]
) -> EnvironmentItem {
    EnvironmentItem(kind: kind, identifier: id, origin: origin, retention: retention, recordedAt: date, metadata: metadata)
}

@Suite("EnvironmentManifest")
struct ManifestTests {
    @Test func serializationRoundTrips() throws {
        let manifest = EnvironmentManifest(items: [
            item(.swiftToolchain, "6.4.3", metadata: ["path": "/home/me/.local/share/swiftly/toolchains/6.4.3"]),
            item(.usbmuxd, "usbmuxd", .preExisting, .protected),
            item(.swiftlyProfileEntry, "~/.profile: swiftly block", metadata: ["note": "a=b;c\td"]),
        ])
        let parsed = try EnvironmentManifest.parse(manifest.serialized())
        #expect(parsed == manifest)
    }

    @Test func recordingAgainKeepsOriginalOriginAndRetention() {
        let first = EnvironmentManifest().recording(item(.swiftToolchain, "6.4.3", .addedByProject, .removable, at: t0))
        // A later run sees Swift already installed and would call it pre-existing.
        let again = first.recording(item(.swiftToolchain, "6.4.3", .preExisting, .protected, at: t1, metadata: ["seen": "again"]))
        let stored = again.item(for: .init(kind: .swiftToolchain, identifier: "6.4.3"))
        #expect(again.items.count == 1)
        #expect(stored?.origin == .addedByProject)
        #expect(stored?.retention == .removable)
        #expect(stored?.recordedAt == t1)
        #expect(stored?.metadata == ["seen": "again"])
    }

    @Test func protectedKindsCannotBeMarkedRemovable() {
        let manifest = EnvironmentManifest(items: [item(.githubCLI, "gh", .addedByProject, .removable)])
        #expect(manifest.validate() == [.protectedKindMarkedRemovable(kind: .githubCLI, identifier: "gh")])
    }

    @Test func preExistingItemsCannotBeMarkedRemovable() {
        let manifest = EnvironmentManifest(items: [item(.swiftToolchain, "5.9", .preExisting, .removable)])
        #expect(manifest.validate() == [.preExistingMarkedRemovable(kind: .swiftToolchain, identifier: "5.9")])
    }

    @Test func emptyIdentifiersAreRejected() {
        let manifest = EnvironmentManifest(items: [item(.swiftPackageCache, "  ")])
        #expect(manifest.validate() == [.emptyIdentifier(kind: .swiftPackageCache)])
    }

    @Test func parseReportsLineNumbersForMalformedInput() {
        #expect(throws: ManifestParseError.malformedLine(number: 2, reason: "expected 6 columns, found 2")) {
            try EnvironmentManifest.parse("# header\nswiftly\tonly-two\n")
        }
        #expect(throws: ManifestParseError.malformedLine(number: 1, reason: "unknown kind 'emulator'")) {
            try EnvironmentManifest.parse("emulator\tx\taddedByProject\tremovable\t2027-01-15T08:00:00Z\t\n")
        }
    }

    @Test func removableKindsAreExactlyTheSwiftSpecificOnes() {
        let removable = Set(EnvironmentItemKind.allCases.filter(\.isRemovableKind))
        #expect(removable == [.swiftToolchain, .swiftly, .swiftlyProfileEntry,
                              .swiftSystemLibrary, .swiftPackageCache, .buildOutput])
    }
}
