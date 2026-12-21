import AppIntents
import Foundation
import Testing
@testable import TapSpend

/// The shape Shortcuts sees: the action's title, parameters and runtime modes, the App Shortcut
/// entry, and the metadata the build extracted into the app bundle for system discovery.
@Suite("Log Apple Pay Payment intent metadata")
struct AppIntentMetadataTests {
    private let wallet = LogApplePayPaymentIntent(
        amount: "12.50", merchant: "Lidl", cardName: "UBB Visa", walletLabel: "Groceries")

    // MARK: Declaration

    @Test func titleNamesTheAction() {
        #expect(String(localized: LogApplePayPaymentIntent.title) == "Log Apple Pay Payment")
    }

    @Test func isDiscoverableInShortcuts() {
        #expect(LogApplePayPaymentIntent.isDiscoverable)
    }

    @Test func runsInTheBackgroundAndMayContinueInTheForeground() {
        let modes = LogApplePayPaymentIntent.supportedModes
        #expect(modes.contains(.background))
        #expect(modes.contains(.foreground(.dynamic)))
    }

    @Test func hasExactlyTheFourOptionalTextParameters() {
        // `@Parameter` stores each value in a wrapper named after it, with a leading underscore.
        let parameters = Mirror(reflecting: LogApplePayPaymentIntent()).children
            .filter { $0.label?.hasPrefix("_") == true }
        #expect(parameters.compactMap(\.label) == ["_amount", "_merchant", "_cardName", "_walletLabel"])
        #expect(parameters.allSatisfy { $0.value is IntentParameter<String?> })
    }

    @Test func parametersAreEmptyUntilWalletSuppliesThem() {
        let intent = LogApplePayPaymentIntent()
        #expect(intent.input == CapturedPaymentInput())
    }

    @Test func parametersMapToTheCapturedPaymentInput() {
        #expect(wallet.input == CapturedPaymentInput(
            amount: "12.50", merchant: "Lidl", cardName: "UBB Visa", walletLabel: "Groceries"))
    }

    @Test func appShortcutsProviderOffersTheAction() {
        #expect(TapSpendShortcuts.appShortcuts.count == 1)
    }

    // MARK: Extracted metadata (what the system reads without running the app)

    @Test func buildExtractedTheActionAndItsParameters() throws {
        let metadata = try ExtractedIntentMetadata.load()
        for expected in ["LogApplePayPaymentIntent", "Log Apple Pay Payment", "Amount", "Merchant", "Card Name", "Wallet Label"] {
            #expect(metadata.contains(expected), "extracted metadata is missing \(expected)")
        }
    }

    /// The extracted action summary lists the three inline parameters in the summary string and
    /// puts Wallet Label in `otherParameterIdentifiers`, the expanded list.
    @Test func buildExtractedTheParameterSummary() throws {
        let summary = try ExtractedIntentMetadata.actionSummary()
        #expect(summary.formatString == "Log ${amount} at ${merchant} with ${cardName}")
        #expect(summary.inlineParameters == ["amount", "merchant", "cardName"])
        #expect(summary.expandedParameters == ["walletLabel"])
    }

    @Test func summaryIsLocalizedInTheStringCatalog() throws {
        let template = "Log ${amount} at ${merchant} with ${cardName}"
        let value = Bundle(for: AppSession.self).localizedString(forKey: template, value: "<missing>", table: nil)
        #expect(value == template)
    }

    @Test func buildExtractedTheShortcutPhrase() throws {
        #expect(try ExtractedIntentMetadata.load().contains("Log a payment in"))
    }
}

/// The App Intents metadata Xcode extracts at build time and the system reads to discover actions.
private enum ExtractedIntentMetadata {
    struct Missing: Error, CustomStringConvertible {
        let path: String
        var description: String { "no extracted App Intents metadata at \(path)" }
    }

    static func fileURL() throws -> URL {
        let url = Bundle(for: AppSession.self).bundleURL
            .appendingPathComponent("Metadata.appintents/extract.actionsdata")
        guard FileManager.default.fileExists(atPath: url.path) else { throw Missing(path: url.path) }
        return url
    }

    static func load() throws -> String {
        String(decoding: try Data(contentsOf: fileURL()), as: UTF8.self)
    }

    struct ActionSummary {
        let formatString: String
        let inlineParameters: [String]
        let expandedParameters: [String]
    }

    /// The summary of `LogApplePayPaymentIntent` from `actions.…actionConfiguration.actionSummary`.
    static func actionSummary() throws -> ActionSummary {
        let url = try fileURL()
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let wrapper = (((root?["actions"] as? [String: Any])?["LogApplePayPaymentIntent"] as? [String: Any])?["actionConfiguration"] as? [String: Any])
            .flatMap { $0["actionSummary"] as? [String: Any] }
            .flatMap { $0["wrapper"] as? [String: Any] }
        let text = wrapper?["summaryString"] as? [String: Any]
        return ActionSummary(
            formatString: text?["formatString"] as? String ?? "",
            inlineParameters: text?["parameterIdentifiers"] as? [String] ?? [],
            expandedParameters: wrapper?["otherParameterIdentifiers"] as? [String] ?? [])
    }
}
