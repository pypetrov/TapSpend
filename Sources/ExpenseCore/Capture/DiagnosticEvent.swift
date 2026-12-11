import Foundation

/// A diagnostic record that cannot carry financial data. Every case holds only flags or numeric
/// error codes, so amounts, merchants, card names and raw amount text have nowhere to go
/// (requirements 16.1, 17.4; design "Error handling"). The app logs `message` and nothing else.
public enum DiagnosticEvent: Hashable, Sendable {
    case storeOpenFailed(code: Int)
    case storeSaveFailed(code: Int)
    case captureSaved(hasAmount: Bool, hasMerchant: Bool, hasCard: Bool)
    case foregroundUnavailable
    case notificationPostFailed(code: Int)
    case staleNotificationOpened

    /// Fixed wording plus numbers and flags only.
    public var message: String {
        switch self {
        case .storeOpenFailed(let code): "store open failed code=\(code)"
        case .storeSaveFailed(let code): "store save failed code=\(code)"
        case .captureSaved(let a, let m, let c): "capture saved amount=\(a) merchant=\(m) card=\(c)"
        case .foregroundUnavailable: "foreground continuation unavailable"
        case .notificationPostFailed(let code): "notification post failed code=\(code)"
        case .staleNotificationOpened: "stale notification opened"
        }
    }

    public var isError: Bool {
        switch self {
        case .storeOpenFailed, .storeSaveFailed, .notificationPostFailed: true
        case .captureSaved, .foregroundUnavailable, .staleNotificationOpened: false
        }
    }
}
