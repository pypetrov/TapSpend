import ExpenseCore
import OSLog

/// The only logging entry point. It accepts `DiagnosticEvent`, which cannot hold financial values,
/// and still marks the text private so a future change cannot leak it (requirements 16.1, 17.4).
enum AppLog {
    private static let logger = Logger(subsystem: "com.ppetrov.tapspend", category: "diagnostics")

    static func record(_ event: DiagnosticEvent) {
        let message = event.message
        if event.isError {
            logger.error("\(message, privacy: .private)")
        } else {
            logger.info("\(message, privacy: .private)")
        }
    }
}
