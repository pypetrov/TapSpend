import Foundation

/// Marker for the cross-platform business-logic module.
///
/// ExpenseCore depends only on the Swift standard library and Foundation so it
/// builds and tests identically on Ubuntu and on Apple platforms.
public enum ExpenseCoreInfo {
    public static let moduleName = "ExpenseCore"
}
