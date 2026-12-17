import Observation

/// State behind the Automation Guide: whether the last attempt to open Shortcuts failed.
@MainActor
@Observable
final class AutomationGuideModel {
    private(set) var openFailed = false

    @ObservationIgnored private let launcher: ShortcutsLauncher

    init(launcher: ShortcutsLauncher) {
        self.launcher = launcher
    }

    func openShortcuts() async {
        openFailed = !(await launcher.openShortcuts())
    }
}
