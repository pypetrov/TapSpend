import Foundation
@testable import ExpenseCore

/// A small deterministic random source, so one generated seed always builds the same store content.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: Int) { state = UInt64(bitPattern: Int64(seed)) &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Store contents for Properties 32 and 33: Unicode text, every currency kind, boundary amounts and dates,
/// cards with several aliases, card quick sets and archived categories.
enum BackupGen {
    /// Text that breaks naive JSON and CSV writers: quotes, commas, line breaks, emoji, Cyrillic, formula starts.
    static let texts = [
        "Lidl", "Ваучер Храна", "Café \"Nero\"", "A, B & C", "line one\nline two", "crlf\r\nend", "🍕 Pizza 🍕",
        "=SUM(A1:A2)", "+359 888", "-minus", "@home", "  spaced  ", "Ünïcödé — dash", "'quoted'", "tab\there",
    ]
    static let amounts = ["0.01", "1", "12.5", "999.99", "100000", "123456789012345678901234567.89", "0.5"]
    static let currencies: [CurrencyCode] = [.eur, .usd, .bgn, .gbp, .huf]
    /// Seconds since 2001 at the edges: whole seconds, sub-millisecond fractions, before 1970 and far ahead.
    static let instants: [Double] = [0, 0.1, 1e-9, -978_307_200.5, 820_000_000.123456789, 1_000_000_000, -1, 3_000_000_000.25]

    static func document(seed: Int) -> BackupDocument {
        var random = SplitMix64(seed: seed)
        func pick<T>(_ items: [T]) -> T { items[Int.random(in: 0..<items.count, using: &random)] }
        func chance(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &random) < percent }
        func instant() -> Date {
            Date(timeIntervalSinceReferenceDate: chance(50) ? pick(instants) : Double.random(in: -1e9...2e9, using: &random))
        }

        // The built-ins, some archived, then up to three custom categories.
        var categories = CategoryCatalog.builtIn.map { category -> CategorySnapshot in
            var copy = category
            copy.isArchived = chance(20)
            return copy
        }
        for index in 0..<Int.random(in: 0...3, using: &random) {
            categories.append(CategorySnapshot(name: "\(pick(texts)) \(index)", symbolName: "tag", colorToken: "blue",
                                               isArchived: chance(30)))
        }
        // At least one active category, as the app keeps.
        if !categories.contains(where: \.isActive) { categories[0].isArchived = false }
        let active = categories.filter(\.isActive).map(\.id)
        func quickSet() -> [UUID] {
            Array(active.shuffled(using: &random).prefix(Int.random(in: 1...min(7, active.count), using: &random)))
        }

        var cards: [CardSnapshot] = []
        for cardIndex in 0..<Int.random(in: 0...3, using: &random) {
            // Unique matching keys: the card and alias numbers are part of every name.
            let aliases = (0..<Int.random(in: 1...3, using: &random)).map { CardAlias(walletName: "\(pick(texts)) \(cardIndex)-\($0)") }
            cards.append(CardSnapshot(alias: aliases[0], additionalAliases: Array(aliases.dropFirst()),
                                      displayName: pick(texts), colorToken: pick(["blue", "green", "purple"])))
        }
        var overrides: [UUID: [UUID]] = [:]
        for card in cards where chance(50) { overrides[card.id] = quickSet() }

        let expenses = (0..<Int.random(in: 0...12, using: &random)).map { _ -> ExpenseSnapshot in
            let money = chance(85) ? Money(amount: Decimal(string: pick(amounts))!, currency: pick(currencies)) : nil
            let category = chance(70) ? pick(categories).id : nil
            let paid = instant()
            return ExpenseSnapshot(
                money: money, rawAmountText: chance(30) ? pick(texts) : nil, merchant: chance(80) ? pick(texts) : nil,
                walletLabel: chance(30) ? pick(texts) : nil, paymentDate: paid, createdAt: instant(), modifiedAt: instant(),
                categorizedAt: category == nil ? nil : instant(), source: chance(70) ? .automated : .manual,
                cardID: !cards.isEmpty && chance(70) ? pick(cards).id : nil, categoryID: category,
                note: chance(30) ? pick(texts) : nil, isPossibleDuplicate: chance(15))
        }
        return BackupDocument(createdAt: instant(), appVersion: "1.0 (\(seed % 100))", categories: categories,
                              cards: cards, quickSets: QuickSetState(defaultCategoryIDs: quickSet(), cardCategoryIDs: overrides),
                              expenses: expenses)
    }
}

extension ExpenseSnapshot {
    /// The same payment under another identifier, for the duplicate-ID corruption.
    func withID(_ id: UUID) -> ExpenseSnapshot {
        ExpenseSnapshot(id: id, money: money, rawAmountText: rawAmountText, merchant: merchant,
                        normalizedMerchant: normalizedMerchant, walletLabel: walletLabel, paymentDate: paymentDate,
                        createdAt: createdAt, modifiedAt: modifiedAt, categorizedAt: categorizedAt, source: source,
                        cardID: cardID, categoryID: categoryID, note: note, isPossibleDuplicate: isPossibleDuplicate)
    }
}
