import Foundation
import PropertyBased
import Testing
@testable import DevEnvironmentCore

/// Feature: apple-pay-expense-tracker, Property 17: Cleanup selection and preservation invariant.
/// Validates: Requirements 20.2, 20.6, 20.8.
@Suite("Property 17: cleanup selection and preservation")
struct CleanupPropertyTests {
    /// Kinds that must never be selected, whatever the manifest says (requirement 20.8).
    static let alwaysProtectedKinds: Set<EnvironmentItemKind> = [
        .githubCLI, .githubLogin, .editor, .editorExtension, .iphoneTool,
        .usbmuxd, .xtool, .xtoolLogin, .installKit, .sourceRepository, .systemPackage,
    ]

    /// Generates one structurally valid item: pre-existing and protected-kind items are
    /// never marked removable, exactly as the CLI and `validate()` require.
    static let itemGenerator = zip(
        Gen<EnvironmentItemKind>.case,
        Gen<EnvironmentItemOrigin>.case,
        Gen<EnvironmentItemRetention>.case,
        Gen.letterOrNumber.string(of: 1...8)
    ).map { kind, origin, requestedRetention, identifier -> EnvironmentItem in
        let retention: EnvironmentItemRetention =
            (origin == .addedByProject && kind.isRemovableKind) ? requestedRetention : .protected
        return EnvironmentItem(
            kind: kind, identifier: identifier, origin: origin, retention: retention,
            recordedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    @Test func planSelectsExactlyTheProjectAddedRemovableItems() async {
        await propertyCheck(count: 500, input: Self.itemGenerator.array(of: 0...30)) { items in
            let manifest = EnvironmentManifest(items: items)
            let plan = try? CleanupPlanner().plan(manifest: manifest, installKit: .complete)
            guard let plan else {
                Issue.record("a valid manifest must always produce a plan")
                return
            }

            // Every project-added removable item is selected, and nothing else is.
            let expected = Set(manifest.items
                .filter { $0.origin == .addedByProject && $0.retention == .removable }
                .map(\.key))
            #expect(Set(plan.removals.map(\.key)) == expected)

            // Nothing pre-existing or protected is ever selected.
            for removal in plan.removals {
                #expect(removal.origin == .addedByProject)
                #expect(removal.retention == .removable)
                #expect(!Self.alwaysProtectedKinds.contains(removal.kind))
            }

            // Every item is either removed or preserved, never both and never dropped.
            #expect(plan.removals.count + plan.preserved.count == manifest.items.count)
            #expect(Set(plan.removals.map(\.key)).isDisjoint(with: Set(plan.preserved.map(\.key))))

            // Toolchains go before swiftly itself, caches and build output last.
            let ranks = plan.removals.map { $0.kind.cleanupRank }
            #expect(ranks == ranks.sorted())
        }
    }

    @Test func anIncompleteKitNeverProducesAPlanForAnyManifest() async {
        let incompleteKits = [
            InstallKitStatus(hasXtool: false, hasDeviceBuild: true, hasInstallScript: true),
            InstallKitStatus(hasXtool: true, hasDeviceBuild: false, hasInstallScript: true),
            InstallKitStatus(hasXtool: true, hasDeviceBuild: true, hasInstallScript: false),
        ]
        let kitIndex = Gen.int(in: 0...(incompleteKits.count - 1))
        await propertyCheck(count: 200, input: Self.itemGenerator.array(of: 0...20), kitIndex) { items, index in
            let manifest = EnvironmentManifest(items: items)
            let kit = incompleteKits[index]
            #expect(throws: CleanupPlanError.self) {
                try CleanupPlanner().plan(manifest: manifest, installKit: kit)
            }
        }
    }

    @Test func serializationPreservesEverySelectionDecision() async {
        await propertyCheck(count: 200, input: Self.itemGenerator.array(of: 0...20)) { items in
            let manifest = EnvironmentManifest(items: items)
            let reloaded = try? EnvironmentManifest.parse(manifest.serialized())
            #expect(reloaded == manifest)
        }
    }
}
