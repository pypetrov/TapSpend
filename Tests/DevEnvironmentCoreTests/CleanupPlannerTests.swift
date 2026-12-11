import Foundation
import Testing
@testable import DevEnvironmentCore

@Suite("CleanupPlanner")
struct CleanupPlannerTests {
    let planner = CleanupPlanner()

    var realisticManifest: EnvironmentManifest {
        EnvironmentManifest(items: [
            item(.swiftToolchain, "6.4.3"),
            item(.swiftly, "1.2.0"),
            item(.swiftlyProfileEntry, "~/.profile"),
            item(.swiftSystemLibrary, "libz3-dev"),
            item(.swiftPackageCache, "~/.cache/org.swift.swiftpm"),
            item(.buildOutput, ".build"),
            item(.usbmuxd, "usbmuxd", .preExisting, .protected),
            item(.githubCLI, "gh", .addedByProject, .protected),
            item(.githubLogin, "github.com", .addedByProject, .protected),
            item(.editorExtension, "sswg.swift-lang", .addedByProject, .protected),
            item(.iphoneTool, "libimobiledevice-utils", .addedByProject, .protected),
            item(.xtool, "1.24.0", .addedByProject, .protected),
            item(.xtoolLogin, "~/.config/xtool", .addedByProject, .protected),
            item(.installKit, "install-kit", .addedByProject, .protected),
        ])
    }

    @Test func selectsOnlySwiftSpecificProjectItems() throws {
        let plan = try planner.plan(manifest: realisticManifest, installKit: .complete)
        #expect(plan.removals.map(\.kind) == [
            .swiftToolchain, .swiftly, .swiftlyProfileEntry,
            .swiftSystemLibrary, .swiftPackageCache, .buildOutput,
        ])
    }

    @Test func preservesGitHubEditorIPhoneToolsAndInstallKit() throws {
        let plan = try planner.plan(manifest: realisticManifest, installKit: .complete)
        let kept = Set(plan.preserved.map(\.kind))
        #expect(kept.isSuperset(of: [.githubCLI, .githubLogin, .editorExtension, .iphoneTool,
                                     .usbmuxd, .xtool, .xtoolLogin, .installKit]))
        #expect(Set(plan.removals.map(\.kind)).isDisjoint(with: kept))
    }

    @Test(arguments: [
        InstallKitStatus(hasXtool: false, hasDeviceBuild: true, hasInstallScript: true),
        InstallKitStatus(hasXtool: true, hasDeviceBuild: false, hasInstallScript: true),
        InstallKitStatus(hasXtool: true, hasDeviceBuild: true, hasInstallScript: false),
        InstallKitStatus(hasXtool: false, hasDeviceBuild: false, hasInstallScript: false),
    ])
    func anyMissingKitComponentStopsPlanning(kit: InstallKitStatus) {
        #expect(throws: CleanupPlanError.installKitIncomplete(missing: kit.missingComponents)) {
            try planner.plan(manifest: realisticManifest, installKit: kit)
        }
    }

    @Test func invalidManifestSelectsNothing() {
        let bad = EnvironmentManifest(items: [item(.swiftToolchain, "5.9", .preExisting, .removable)])
        #expect(throws: CleanupPlanError.invalidManifest([.preExistingMarkedRemovable(kind: .swiftToolchain, identifier: "5.9")])) {
            try planner.plan(manifest: bad, installKit: .complete)
        }
    }

    @Test func emptyManifestProducesAnEmptyPlan() throws {
        let plan = try planner.plan(manifest: EnvironmentManifest(), installKit: .complete)
        #expect(plan.isEmpty)
        #expect(plan.preserved.isEmpty)
    }

    @Test func installKitInspectionRequiresAllThreeFiles() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("kit-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        #expect(InstallKitStatus.inspect(directory: dir) == InstallKitStatus(hasXtool: false, hasDeviceBuild: false, hasInstallScript: false))

        for name in ["xtool-1.24.0-x86_64.AppImage", "TapSpend-unsigned.ipa", "install-on-iphone.sh"] {
            #expect(fm.createFile(atPath: dir.appendingPathComponent(name).path, contents: Data()))
        }
        #expect(InstallKitStatus.inspect(directory: dir) == .complete)
    }
}
