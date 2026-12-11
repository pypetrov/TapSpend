import Foundation
import PropertyBased
@testable import ExpenseCore

/// Generators shared by the property tests.
enum TestGen {
    /// Random UUIDs from 16 random bytes.
    static let uuid = Gen.uint8().array(of: 16).map { b in
        UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// Pieces for free-form names: ASCII, accented Latin, Cyrillic, digits, whitespace of several kinds
    /// and emoji. Characters whose case or diacritic behaviour differs between platforms are avoided.
    static let namePieces: [String] = [
        "a", "B", "c", "D", "e", "Z", "q", "7", "é", "É", "ü", "ñ", "я", "Я", "д", "К", "1", "-", "&",
        " ", " ", "\t", "\u{00A0}", "👨‍👩‍👧", "😀",
    ]

    /// Any name, possibly empty or only whitespace: up to 34 pieces.
    static let name = Gen.int(in: 0...(namePieces.count - 1)).array(of: 0...34).map { indexes in
        indexes.map { namePieces[$0] }.joined()
    }

    /// Up to 12 pieces, for names in a generated catalogue.
    static let shortName = Gen.int(in: 0...(namePieces.count - 1)).array(of: 0...12).map { indexes in
        indexes.map { namePieces[$0] }.joined()
    }

    /// Up to 14 pieces, so most names fall inside the 30-character limit.
    static let mediumName = Gen.int(in: 0...(namePieces.count - 1)).array(of: 0...14).map { indexes in
        indexes.map { namePieces[$0] }.joined()
    }

    /// Deterministic shuffle driven by a seed, so generators stay simple and failures reproduce.
    static func shuffled<T>(_ items: [T], seed: Int) -> [T] {
        var array = items
        var state = UInt64(truncatingIfNeeded: seed) &+ 0x9E37_79B9_7F4A_7C15
        guard array.count > 1 else { return array }
        for i in stride(from: array.count - 1, to: 0, by: -1) {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let j = Int((state >> 33) % UInt64(i + 1))
            array.swapAt(i, j)
        }
        return array
    }

    /// Removes repeated elements, keeping first occurrences in order.
    static func unique<T: Hashable>(_ items: [T]) -> [T] {
        var seen = Set<T>()
        return items.filter { seen.insert($0).inserted }
    }
}
