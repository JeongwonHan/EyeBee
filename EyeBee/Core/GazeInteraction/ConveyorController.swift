import Foundation

/// Column-paged conveyor for screens with more cards than fit on one 2x2 page.
///
/// FROZEN for future use. Edge-gaze scroll was descoped on device (P4 — the scroll
/// bands caught on adjacent cards / the margin), so the live grid shows only the first
/// four cards and this controller is currently unwired (the live `CardGridView` only
/// references it in a comment). Kept for a future revisit of >4-card screens (e.g. the
/// emoji screen's last four cards, currently unreachable). Logic + fixtures stay covered
/// by `ConveyorControllerTests` / `UnifiedCardFlowTests`.
///
/// Cards are laid out column-major (column 0 = indices 0,1; column 1 = 2,3; …).
/// The conveyor shows `columnCount` columns at a time and scrolls one column per
/// step. It only activates past a full page (v2 spec §5: "카드 5개↑에서만 활성"),
/// so curated 4-card paths never trigger it — it exists for dynamic paths and is
/// validated with test fixtures.
@Observable
final class ConveyorController {

    enum PeekSide: Equatable {
        case left
        case right
    }

    let totalCards: Int
    let columnCount: Int
    let rowCount: Int

    private(set) var columnOffset: Int = 0
    /// Set by the host during a column slide so the gaze controller ignores ticks
    /// until the animation settles (mirrors `DepthNavigator.isTransitioning`).
    var isTransitioning = false

    init(
        totalCards: Int,
        columnCount: Int = GazeLayout.columnCount,
        rowCount: Int = GazeLayout.rowCount
    ) {
        self.totalCards = max(0, totalCards)
        self.columnCount = max(1, columnCount)
        self.rowCount = max(1, rowCount)
    }

    // MARK: - Geometry

    var pageSize: Int { columnCount * rowCount }

    /// Total number of columns needed to hold every card.
    var totalColumns: Int {
        Int((Double(totalCards) / Double(rowCount)).rounded(.up))
    }

    /// Conveyor behavior only applies once cards exceed a single page.
    var isActive: Bool { totalCards > pageSize }

    var maxOffset: Int { max(0, totalColumns - columnCount) }

    // MARK: - Scroll state

    var canScrollLeft: Bool { isActive && columnOffset > 0 }
    var canScrollRight: Bool { isActive && columnOffset < maxOffset }

    /// A single side peek — the scrollable direction, right-prioritized so only
    /// one peek shows at a time (v2 spec §5 "단일 측면 빼꼼").
    var peekSide: PeekSide? {
        if canScrollRight { return .right }
        if canScrollLeft { return .left }
        return nil
    }

    @discardableResult
    func scrollRight() -> Bool {
        guard canScrollRight else { return false }
        let from = columnOffset
        columnOffset += 1
        InteractionLogger.shared.emit(.scroll(fromColumn: from, toColumn: columnOffset))
        return true
    }

    @discardableResult
    func scrollLeft() -> Bool {
        guard canScrollLeft else { return false }
        let from = columnOffset
        columnOffset -= 1
        InteractionLogger.shared.emit(.scroll(fromColumn: from, toColumn: columnOffset))
        return true
    }

    // MARK: - Visible cards

    /// Number of cards actually present in a given column (the last column may be
    /// partial when `totalCards` is not a multiple of `rowCount`).
    func cardsInColumn(_ column: Int) -> Int {
        guard column >= 0, column < totalColumns else { return 0 }
        let start = column * rowCount
        return min(rowCount, totalCards - start)
    }

    /// Card index for a **row-major** grid slot (0…pageSize-1) in the current
    /// window. The grid is laid out column-major (slot col/row → card column
    /// `columnOffset + col`), so adjacent rows in a column are consecutive cards.
    /// Returns nil for empty slots (partial final column).
    func cardIndex(forGridSlot slot: Int) -> Int? {
        guard slot >= 0, slot < pageSize else { return nil }
        let column = slot % columnCount
        let row = slot / columnCount
        let firstColumn = isActive ? columnOffset : 0
        let index = (firstColumn + column) * rowCount + row
        return index < totalCards ? index : nil
    }

    /// Indices of the cards visible in the current window, in display order.
    func visibleCardIndices() -> [Int] {
        let firstColumn = isActive ? columnOffset : 0
        let lastColumn = min(firstColumn + columnCount, totalColumns)
        guard firstColumn < lastColumn else { return [] }

        return (firstColumn..<lastColumn).flatMap { column -> [Int] in
            let start = column * rowCount
            let end = min(start + rowCount, totalCards)
            return Array(start..<end)
        }
    }

    /// A lone card in an odd final column fills the column height (v2 spec §4:
    /// "홀수 끝열의 1개 카드 = 열 높이를 세로로 꽉 채움").
    func isFullHeightCard(at index: Int) -> Bool {
        guard index >= 0, index < totalCards else { return false }
        let column = index / rowCount
        return column == totalColumns - 1 && cardsInColumn(column) == 1
    }
}
