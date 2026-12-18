import Foundation

/// Launch arguments that only the UI tests use. They exist in Debug builds only, so a Release
/// build, and any normal launch, ignores them.
enum UITestLaunch {
    /// Pass `-tapspend.uiTest.resetStore YES` to start from a first-install state: the saved
    /// preferences and the expense store are deleted before the app opens anything. Other launch
    /// arguments (such as the onboarding step) are not saved preferences and still apply.
    static let resetStoreKey = "tapspend.uiTest.resetStore"

    /// Call once at launch, before the store or the preferences are read.
    static func prepare() {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: resetStoreKey) else { return }
        resetSavedState()
        #endif
    }

    #if DEBUG
    private static func resetSavedState() {
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        // The store file and its -wal and -shm companions all live in this directory.
        if let url = try? PersistenceController.defaultStoreURL() {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
    }
    #endif
}
