import Foundation

/// What the retained Install Kit contains. Cleanup refuses to run without all three,
/// because deleting the toolchain is only safe once the weekly reinstall still works.
public struct InstallKitStatus: Equatable, Sendable {
    public var hasXtool: Bool
    public var hasDeviceBuild: Bool
    public var hasInstallScript: Bool

    public init(hasXtool: Bool, hasDeviceBuild: Bool, hasInstallScript: Bool) {
        self.hasXtool = hasXtool
        self.hasDeviceBuild = hasDeviceBuild
        self.hasInstallScript = hasInstallScript
    }

    public static let complete = InstallKitStatus(hasXtool: true, hasDeviceBuild: true, hasInstallScript: true)

    public var missingComponents: [String] {
        var missing: [String] = []
        if !hasXtool { missing.append("xtool") }
        if !hasDeviceBuild { missing.append("device build (TapSpend-unsigned.ipa)") }
        if !hasInstallScript { missing.append("install script (install-on-iphone.sh)") }
        return missing
    }

    /// Inspects a directory laid out like `install-kit/`.
    public static func inspect(directory: URL, fileManager: FileManager = .default) -> InstallKitStatus {
        func exists(_ name: String) -> Bool {
            fileManager.fileExists(atPath: directory.appendingPathComponent(name).path)
        }
        let contents = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        let hasXtool = contents.contains { $0 == "xtool" || ($0.hasPrefix("xtool-") && $0.hasSuffix(".AppImage")) }
        return InstallKitStatus(
            hasXtool: hasXtool,
            hasDeviceBuild: exists("TapSpend-unsigned.ipa"),
            hasInstallScript: exists("install-on-iphone.sh")
        )
    }
}

public enum CleanupPlanError: Error, Equatable, CustomStringConvertible {
    case invalidManifest([ManifestIssue])
    case installKitIncomplete(missing: [String])

    public var description: String {
        switch self {
        case .invalidManifest(let issues):
            return "The manifest is invalid:\n" + issues.map { "  - \($0)" }.joined(separator: "\n")
        case .installKitIncomplete(let missing):
            return "The Install Kit is incomplete (missing: \(missing.joined(separator: ", "))). Nothing was removed."
        }
    }
}

/// The result of planning: what would be removed and what is deliberately kept.
public struct CleanupPlan: Equatable, Sendable {
    public let removals: [EnvironmentItem]
    public let preserved: [EnvironmentItem]

    public var isEmpty: Bool { removals.isEmpty }
}

public struct CleanupPlanner: Sendable {
    public init() {}

    /// Selects exactly the items that were added by the project and are removable.
    ///
    /// Throws, without selecting anything, if the manifest is inconsistent or the
    /// Install Kit is incomplete.
    public func plan(manifest: EnvironmentManifest, installKit: InstallKitStatus) throws -> CleanupPlan {
        let issues = manifest.validate()
        guard issues.isEmpty else { throw CleanupPlanError.invalidManifest(issues) }

        let missing = installKit.missingComponents
        guard missing.isEmpty else { throw CleanupPlanError.installKitIncomplete(missing: missing) }

        let selected = manifest.items
            .filter(\.isSelectableForRemoval)
            .sorted {
                if $0.kind.cleanupRank != $1.kind.cleanupRank { return $0.kind.cleanupRank < $1.kind.cleanupRank }
                return $0.identifier < $1.identifier
            }
        let selectedKeys = Set(selected.map(\.key))
        let preserved = manifest.items.filter { !selectedKeys.contains($0.key) }
        return CleanupPlan(removals: selected, preserved: preserved)
    }
}
