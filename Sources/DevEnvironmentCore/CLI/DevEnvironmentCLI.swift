import Foundation

/// Command-line front end used by `scripts/dev-setup.sh` and `scripts/dev-cleanup.sh`.
///
///     dev-environment validate <manifest>
///     dev-environment record <manifest> --kind K --id ID --origin O [--retention R] [--meta k=v]...
///     dev-environment plan <manifest> --kit <dir> [--porcelain]
///
/// Exit codes: 0 success, 1 usage or data error, 2 Install Kit incomplete.
public enum DevEnvironmentCLI {
    public static let usage = """
    usage:
      dev-environment validate <manifest>
      dev-environment record <manifest> --kind <kind> --id <identifier> --origin <preExisting|addedByProject> [--retention <removable|protected>] [--meta key=value]...
      dev-environment plan <manifest> --kit <install-kit-dir> [--porcelain]
    """

    public static func run(
        arguments: [String],
        now: Date = Date(),
        output: (String) -> Void,
        error: (String) -> Void
    ) -> Int32 {
        guard let command = arguments.first else {
            error(usage)
            return 1
        }
        let rest = Array(arguments.dropFirst())
        switch command {
        case "validate": return validate(rest, output: output, error: error)
        case "record": return record(rest, now: now, output: output, error: error)
        case "plan": return plan(rest, output: output, error: error)
        default:
            error("unknown command '\(command)'\n\(usage)")
            return 1
        }
    }

    // MARK: validate

    private static func validate(_ args: [String], output: (String) -> Void, error: (String) -> Void) -> Int32 {
        guard args.count == 1 else { error(usage); return 1 }
        switch load(path: args[0]) {
        case .failure(let message):
            error(message)
            return 1
        case .success(let manifest):
            let issues = manifest.validate()
            if issues.isEmpty {
                output("manifest ok (\(manifest.items.count) items)")
                return 0
            }
            issues.forEach { error("invalid: \($0)") }
            return 1
        }
    }

    // MARK: record

    private static func record(_ args: [String], now: Date, output: (String) -> Void, error: (String) -> Void) -> Int32 {
        guard let path = args.first else { error(usage); return 1 }
        var kind: EnvironmentItemKind?
        var identifier: String?
        var origin: EnvironmentItemOrigin?
        var retention: EnvironmentItemRetention?
        var metadata: [String: String] = [:]

        var index = 1
        func value(for flag: String) -> String? {
            index += 1
            guard index < args.count else {
                error("missing value for \(flag)")
                return nil
            }
            return args[index]
        }
        while index < args.count {
            let flag = args[index]
            switch flag {
            case "--kind":
                guard let v = value(for: flag) else { return 1 }
                guard let parsed = EnvironmentItemKind(rawValue: v) else { error("unknown kind '\(v)'"); return 1 }
                kind = parsed
            case "--id":
                guard let v = value(for: flag) else { return 1 }
                identifier = v
            case "--origin":
                guard let v = value(for: flag) else { return 1 }
                guard let parsed = EnvironmentItemOrigin(rawValue: v) else { error("unknown origin '\(v)'"); return 1 }
                origin = parsed
            case "--retention":
                guard let v = value(for: flag) else { return 1 }
                guard let parsed = EnvironmentItemRetention(rawValue: v) else { error("unknown retention '\(v)'"); return 1 }
                retention = parsed
            case "--meta":
                guard let v = value(for: flag) else { return 1 }
                let parts = v.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard parts.count == 2 else { error("--meta expects key=value, got '\(v)'"); return 1 }
                metadata[String(parts[0])] = String(parts[1])
            default:
                error("unknown option '\(flag)'\n\(usage)")
                return 1
            }
            index += 1
        }

        guard let kind, let identifier, let origin else {
            error("--kind, --id and --origin are required\n\(usage)")
            return 1
        }

        // Safe default: only project-added Swift-specific items are ever removable.
        let resolvedRetention = retention
            ?? ((origin == .addedByProject && kind.isRemovableKind) ? .removable : .protected)

        let existing: EnvironmentManifest
        if FileManager.default.fileExists(atPath: path) {
            switch load(path: path) {
            case .failure(let message): error(message); return 1
            case .success(let manifest): existing = manifest
            }
        } else {
            existing = EnvironmentManifest()
        }

        let item = EnvironmentItem(
            kind: kind, identifier: identifier, origin: origin,
            retention: resolvedRetention, recordedAt: now, metadata: metadata
        )
        let updated = existing.recording(item)
        let issues = updated.validate()
        guard issues.isEmpty else {
            issues.forEach { error("invalid: \($0)") }
            return 1
        }

        do {
            let directory = URL(fileURLWithPath: path).deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try updated.serialized().write(toFile: path, atomically: true, encoding: .utf8)
        } catch let writeError {
            error("could not write manifest: \(writeError)")
            return 1
        }

        let stored = updated.item(for: item.key)!
        output("recorded \(stored.kind.rawValue) '\(stored.identifier)' (\(stored.origin.rawValue), \(stored.retention.rawValue))")
        return 0
    }

    // MARK: plan

    private static func plan(_ args: [String], output: (String) -> Void, error: (String) -> Void) -> Int32 {
        guard let path = args.first else { error(usage); return 1 }
        var kitDirectory: String?
        var porcelain = false
        var index = 1
        while index < args.count {
            switch args[index] {
            case "--kit":
                index += 1
                guard index < args.count else { error("missing value for --kit"); return 1 }
                kitDirectory = args[index]
            case "--porcelain":
                porcelain = true
            default:
                error("unknown option '\(args[index])'\n\(usage)")
                return 1
            }
            index += 1
        }
        guard let kitDirectory else { error("--kit is required\n\(usage)"); return 1 }

        let manifest: EnvironmentManifest
        switch load(path: path) {
        case .failure(let message): error(message); return 1
        case .success(let loaded): manifest = loaded
        }

        let kit = InstallKitStatus.inspect(directory: URL(fileURLWithPath: kitDirectory))
        let plan: CleanupPlan
        do {
            plan = try CleanupPlanner().plan(manifest: manifest, installKit: kit)
        } catch let planError as CleanupPlanError {
            error("\(planError)")
            if case .installKitIncomplete = planError { return 2 }
            return 1
        } catch let unexpected {
            error("unexpected error: \(unexpected)")
            return 1
        }

        if porcelain {
            for item in plan.removals { output(porcelainLine("REMOVE", item)) }
            for item in plan.preserved { output(porcelainLine("KEEP", item)) }
        } else {
            output("Dry run: nothing has been changed.")
            output(plan.removals.isEmpty ? "Nothing to remove." : "Would remove (\(plan.removals.count)):")
            for item in plan.removals { output("  - \(item.kind.rawValue): \(item.identifier)") }
            output("Would keep (\(plan.preserved.count)):")
            for item in plan.preserved {
                output("  - \(item.kind.rawValue): \(item.identifier) [\(item.origin.rawValue), \(item.retention.rawValue)]")
            }
        }
        return 0
    }

    // MARK: helpers

    private enum LoadResult {
        case success(EnvironmentManifest)
        case failure(String)
    }

    private static func load(path: String) -> LoadResult {
        guard let data = FileManager.default.contents(atPath: path),
              let text = String(data: data, encoding: .utf8) else {
            return .failure("cannot read manifest at \(path)")
        }
        do {
            return .success(try EnvironmentManifest.parse(text))
        } catch {
            return .failure("\(error)")
        }
    }

    private static func porcelainLine(_ verb: String, _ item: EnvironmentItem) -> String {
        let metadata = item.metadata
            .sorted { $0.key < $1.key }
            .map { "\(EnvironmentManifest.escape($0.key))=\(EnvironmentManifest.escape($0.value))" }
            .joined(separator: ";")
        return [verb, item.kind.rawValue, EnvironmentManifest.escape(item.identifier), metadata].joined(separator: "\t")
    }
}
