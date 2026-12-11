import Foundation

/// The list of everything the project added to (or found on) the developer's machine.
///
/// Stored as a tab-separated file so the shell setup script can append to it. When
/// the same item is recorded again, its original origin and retention are kept:
/// rerunning setup after Swift is installed must not reclassify Swift as pre-existing.
public struct EnvironmentManifest: Equatable, Sendable {
    public private(set) var items: [EnvironmentItem]

    public init(items: [EnvironmentItem] = []) {
        self.items = []
        for item in items {
            self = self.recording(item)
        }
    }

    public func item(for key: EnvironmentItem.Key) -> EnvironmentItem? {
        items.first { $0.key == key }
    }

    /// Records an item. If the same kind and identifier already exist, only the
    /// timestamp and metadata are refreshed; origin and retention never change.
    public func recording(_ item: EnvironmentItem) -> EnvironmentManifest {
        var copy = self
        if let index = copy.items.firstIndex(where: { $0.key == item.key }) {
            let existing = copy.items[index]
            copy.items[index] = EnvironmentItem(
                kind: existing.kind,
                identifier: existing.identifier,
                origin: existing.origin,
                retention: existing.retention,
                recordedAt: item.recordedAt,
                metadata: item.metadata
            )
        } else {
            copy.items.append(item)
        }
        return copy
    }

    public func validate() -> [ManifestIssue] {
        var issues: [ManifestIssue] = []
        for item in items {
            if item.identifier.trimmingCharacters(in: .whitespaces).isEmpty {
                issues.append(.emptyIdentifier(kind: item.kind))
            }
            if item.retention == .removable && !item.kind.isRemovableKind {
                issues.append(.protectedKindMarkedRemovable(kind: item.kind, identifier: item.identifier))
            }
            if item.origin == .preExisting && item.retention == .removable {
                issues.append(.preExistingMarkedRemovable(kind: item.kind, identifier: item.identifier))
            }
        }
        return issues
    }
}

// MARK: - Tab-separated serialization

public enum ManifestParseError: Error, Equatable, CustomStringConvertible {
    case malformedLine(number: Int, reason: String)

    public var description: String {
        switch self {
        case .malformedLine(let number, let reason):
            return "manifest line \(number): \(reason)"
        }
    }
}

extension EnvironmentManifest {
    public static let header = "# kind\tidentifier\torigin\tretention\trecorded_at\tmetadata"

    public func serialized() -> String {
        var lines = [Self.header]
        for item in items {
            let metadata = item.metadata
                .sorted { $0.key < $1.key }
                .map { "\(Self.escape($0.key))=\(Self.escape($0.value))" }
                .joined(separator: ";")
            lines.append([
                item.kind.rawValue,
                Self.escape(item.identifier),
                item.origin.rawValue,
                item.retention.rawValue,
                Self.format(item.recordedAt),
                metadata,
            ].joined(separator: "\t"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func parse(_ text: String) throws -> EnvironmentManifest {
        var manifest = EnvironmentManifest()
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (offset, rawLine) in lines.enumerated() {
            let number = offset + 1
            let line = String(rawLine)
            if line.isEmpty || line.hasPrefix("#") { continue }

            let columns = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard columns.count == 6 else {
                throw ManifestParseError.malformedLine(number: number, reason: "expected 6 columns, found \(columns.count)")
            }
            guard let kind = EnvironmentItemKind(rawValue: columns[0]) else {
                throw ManifestParseError.malformedLine(number: number, reason: "unknown kind '\(columns[0])'")
            }
            guard let origin = EnvironmentItemOrigin(rawValue: columns[2]) else {
                throw ManifestParseError.malformedLine(number: number, reason: "unknown origin '\(columns[2])'")
            }
            guard let retention = EnvironmentItemRetention(rawValue: columns[3]) else {
                throw ManifestParseError.malformedLine(number: number, reason: "unknown retention '\(columns[3])'")
            }
            guard let date = parseDate(columns[4]) else {
                throw ManifestParseError.malformedLine(number: number, reason: "invalid timestamp '\(columns[4])'")
            }

            var metadata: [String: String] = [:]
            if !columns[5].isEmpty {
                for pair in columns[5].split(separator: ";", omittingEmptySubsequences: true) {
                    let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                    guard parts.count == 2 else {
                        throw ManifestParseError.malformedLine(number: number, reason: "invalid metadata '\(pair)'")
                    }
                    metadata[unescape(String(parts[0]))] = unescape(String(parts[1]))
                }
            }

            manifest = manifest.recording(EnvironmentItem(
                kind: kind,
                identifier: unescape(columns[1]),
                origin: origin,
                retention: retention,
                recordedAt: date,
                metadata: metadata
            ))
        }
        return manifest
    }

    // Percent-encoding for the characters that structure the file.
    static func escape(_ value: String) -> String {
        var result = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "%": result += "%25"
            case "\t": result += "%09"
            case "\n": result += "%0A"
            case "\r": result += "%0D"
            case ";": result += "%3B"
            case "=": result += "%3D"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    static func unescape(_ value: String) -> String {
        let scalars = Array(value.unicodeScalars)
        var output = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if scalar == "%", index + 2 < scalars.count {
                var hex = String.UnicodeScalarView()
                hex.append(scalars[index + 1])
                hex.append(scalars[index + 2])
                if let code = UInt32(String(hex), radix: 16), let decoded = Unicode.Scalar(code) {
                    output.append(decoded)
                    index += 3
                    continue
                }
            }
            output.append(scalar)
            index += 1
        }
        return String(output)
    }

    static func format(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
