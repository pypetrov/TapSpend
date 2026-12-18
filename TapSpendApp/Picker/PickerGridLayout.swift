import SwiftUI
/// How many columns the category tiles use, so any count from 1 to 7 forms a balanced block:
///
///     1: [1]   2: [2]   3: [3]   4: [2,2]   5: [3,2]   6: [3,3]   7: [4,3]
///
/// At accessibility text sizes a tile needs the full width for its name, so every count is one column.
struct PickerGridLayout: Equatable {
    let tileCount: Int
    let columns: Int
    init(tileCount: Int, isAccessibilitySize: Bool) {
        self.tileCount = max(tileCount, 0)
        columns = isAccessibilitySize ? 1 : Self.columns(forTileCount: tileCount)
    }
    /// The widest row, with the rows below it never longer.
    static func columns(forTileCount count: Int) -> Int {
        switch count {
        case ...1: 1
        case 2: 2
        case 3: 3
        case 4: 2
        case 5, 6: 3
        default: 4
        }
    }
    /// How many tiles each row holds, top to bottom; the last row may be shorter.
    var rowLengths: [Int] { Self.rowLengths(tileCount: tileCount, columns: columns) }
    static func rowLengths(tileCount: Int, columns: Int) -> [Int] {
        guard tileCount > 0, columns > 0 else { return [] }
        let rest = tileCount % columns
        return Array(repeating: columns, count: tileCount / columns) + (rest > 0 ? [rest] : [])
    }
    /// Tiles that stack their icon above the name; a single column puts the icon beside it instead.
    var stacksIconAboveName: Bool { columns > 1 }
}
/// Lays out equal-width tiles in rows of `columns`, centring a shorter last row. Every tile in a
/// row takes the height of the tallest one, so large text cannot make neighbours overlap.
struct BalancedTileGrid: Layout {
    let columns: Int
    let spacing: CGFloat
    private func tileWidth(in width: CGFloat) -> CGFloat {
        let gaps = CGFloat(columns - 1) * spacing
        return max((width - gaps) / CGFloat(columns), 0)
    }
    private func rowLengths(_ subviews: Subviews) -> [Int] {
        PickerGridLayout.rowLengths(tileCount: subviews.count, columns: columns)
    }
    private func rowHeights(_ subviews: Subviews, tileWidth: CGFloat) -> [CGFloat] {
        var index = 0
        let proposal = ProposedViewSize(width: tileWidth, height: nil)
        return rowLengths(subviews).map { length in
            defer { index += length }
            return subviews[index..<index + length].map { $0.sizeThatFits(proposal).height }.max() ?? 0
        }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let heights = rowHeights(subviews, tileWidth: tileWidth(in: width))
        let gaps = CGFloat(max(heights.count - 1, 0)) * spacing
        return CGSize(width: width, height: heights.reduce(0, +) + gaps)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = tileWidth(in: bounds.width)
        let heights = rowHeights(subviews, tileWidth: width)
        var index = 0
        var y = bounds.minY
        for (row, length) in rowLengths(subviews).enumerated() {
            let rowWidth = CGFloat(length) * width + CGFloat(length - 1) * spacing
            var x = bounds.minX + (bounds.width - rowWidth) / 2
            for _ in 0..<length {
                subviews[index].place(
                    at: CGPoint(x: x, y: y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: heights[row])
                )
                x += width + spacing
                index += 1
            }
            y += heights[row] + spacing
        }
    }
}
