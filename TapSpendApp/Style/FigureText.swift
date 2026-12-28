import ExpenseCore
import Foundation

/// A label and its value, as the presenters hand them to the views, so each part gets its own Text_Role (37.4).
struct FigureText: Equatable, Sendable {
    /// "Spent so far".
    let label: String
    /// "€80.00".
    let value: String
    /// The pair as VoiceOver reads it, label first.
    var accessibilityLabel: String { "\(label), \(value)" }
}

/// A comparison with a previous period, shown as a Change_Badge (37.6).
struct ChangeText: Equatable, Sendable {
    let direction: ChangeDirection
    /// The words, such as "€12.00 more than last month". They state the direction, so the tone is never needed.
    let text: String
}
