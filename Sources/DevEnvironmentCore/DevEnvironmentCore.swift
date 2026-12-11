import Foundation

/// Marker for the development-only tooling module (manifest and cleanup planning).
/// This module is never linked into the TapSpend iOS app.
public enum DevEnvironmentCoreInfo {
    public static let moduleName = "DevEnvironmentCore"
}
