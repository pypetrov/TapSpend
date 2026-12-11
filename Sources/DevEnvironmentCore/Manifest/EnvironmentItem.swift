import Foundation

/// Where an item came from: the machine already had it, or this project added it.
public enum EnvironmentItemOrigin: String, Codable, Sendable, CaseIterable {
    case preExisting
    case addedByProject
}

/// Whether final cleanup may delete an item.
public enum EnvironmentItemRetention: String, Codable, Sendable, CaseIterable {
    case removable
    case protected
}

/// The kinds of things the setup script can record.
///
/// Only the Swift-specific kinds are removable (requirement 20.7). Everything else
/// is protected by kind, so a mislabelled manifest can never cause its deletion.
public enum EnvironmentItemKind: String, Codable, Sendable, CaseIterable {
    // Removable, Swift-specific
    case swiftToolchain
    case swiftly
    case swiftlyProfileEntry
    case swiftSystemLibrary
    case swiftPackageCache
    case buildOutput

    // Always protected
    case githubCLI
    case githubLogin
    case editor
    case editorExtension
    case iphoneTool
    case usbmuxd
    case xtool
    case xtoolLogin
    case installKit
    case sourceRepository
    case systemPackage

    /// True for the only kinds cleanup is ever allowed to remove.
    public var isRemovableKind: Bool {
        switch self {
        case .swiftToolchain, .swiftly, .swiftlyProfileEntry,
             .swiftSystemLibrary, .swiftPackageCache, .buildOutput:
            return true
        default:
            return false
        }
    }

    /// Execution order for cleanup: toolchains go before swiftly itself, and so on.
    var cleanupRank: Int {
        switch self {
        case .swiftToolchain: return 0
        case .swiftly: return 1
        case .swiftlyProfileEntry: return 2
        case .swiftSystemLibrary: return 3
        case .swiftPackageCache: return 4
        case .buildOutput: return 5
        default: return Int.max
        }
    }
}

/// One tool, package, file or setting that lives outside the project folder.
public struct EnvironmentItem: Hashable, Sendable {
    public let kind: EnvironmentItemKind
    public let identifier: String
    public let origin: EnvironmentItemOrigin
    public let retention: EnvironmentItemRetention
    public let recordedAt: Date
    public let metadata: [String: String]

    public init(
        kind: EnvironmentItemKind,
        identifier: String,
        origin: EnvironmentItemOrigin,
        retention: EnvironmentItemRetention,
        recordedAt: Date,
        metadata: [String: String] = [:]
    ) {
        self.kind = kind
        self.identifier = identifier
        self.origin = origin
        self.retention = retention
        self.recordedAt = recordedAt
        self.metadata = metadata
    }

    /// Identity of the thing itself, independent of when or how it was recorded.
    public struct Key: Hashable, Sendable {
        public let kind: EnvironmentItemKind
        public let identifier: String
    }

    public var key: Key { Key(kind: kind, identifier: identifier) }

    /// True when cleanup is allowed to remove this item.
    public var isSelectableForRemoval: Bool {
        origin == .addedByProject && retention == .removable && kind.isRemovableKind
    }
}

/// A problem found while validating a manifest.
public enum ManifestIssue: Equatable, Sendable, CustomStringConvertible {
    case emptyIdentifier(kind: EnvironmentItemKind)
    case protectedKindMarkedRemovable(kind: EnvironmentItemKind, identifier: String)
    case preExistingMarkedRemovable(kind: EnvironmentItemKind, identifier: String)

    public var description: String {
        switch self {
        case .emptyIdentifier(let kind):
            return "\(kind.rawValue): identifier is empty"
        case .protectedKindMarkedRemovable(let kind, let identifier):
            return "\(kind.rawValue) '\(identifier)': this kind is always protected but is marked removable"
        case .preExistingMarkedRemovable(let kind, let identifier):
            return "\(kind.rawValue) '\(identifier)': pre-existing items must never be removable"
        }
    }
}
