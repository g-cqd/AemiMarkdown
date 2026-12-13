internal import Contracts

extension MarkdownParser {
    static let tabStop = 4

    /// Computes columns remaining until the next 4-column CommonMark tab stop (`1 ... 4`).
    @Proof(.realizes, .smt2("columnsToNextTabStop"))
    @Spec(
        requires: ["column >= 0", "column <= 1_000_000_000"],
        ensures: ["result >= 1", "result <= 4", "(column + result) % 4 == 0"]
    )
    @inline(__always)
    static func columnsToNextTabStop(column: Int) -> Int {
        4 - (column % 4)
    }

    /// Computes the number of columns consumed from a tab when advancing by `remaining` columns.
    @Proof(.realizes, .smt2("tabConsumeStep"))
    @Spec(
        requires: ["remaining >= 1", "toTab >= 1", "toTab <= 4"],
        ensures: ["result >= 1", "result <= remaining", "result <= toTab"]
    )
    @inline(__always)
    static func tabConsumeStep(remaining: Int, toTab: Int) -> Int {
        remaining < toTab ? remaining : toTab
    }

    /// The byte at `index` in the current line, or 0 past its end.
    @inline(__always)
    mutating func peek(_ index: Int, _ end: Int) -> UInt8 { index < end ? source[index] : 0 }

    /// Finds the first byte that is not a space or a tab, from the cursor, and the indent and blankness that follow from it.
    mutating func findFirstNonspace(_ end: Int) {
        // Each open block of a line asks, and most do not move the cursor: the answer is kept for the cursor it was found at.
        if state.offset == state.scannedOffset, state.column == state.scannedColumn, end == state.scannedEnd { return }
        state.scannedOffset = state.offset
        state.scannedColumn = state.column
        state.scannedEnd = end
        var i = state.offset
        var column = state.column
        var toTab = Self.columnsToNextTabStop(column: column)
        while i < end {
            let byte = source[i]
            if byte == 0x20 {
                i += 1
                column += 1
                toTab -= 1
                if toTab == 0 { toTab = Self.tabStop }
            } else if byte == 0x09 {
                i += 1
                column += toTab
                toTab = Self.tabStop
            } else {
                break
            }
        }
        state.firstNonspace = i
        state.firstNonspaceColumn = column
        state.indent = column - state.column
        state.blank = i >= end
    }

    /// Moves the cursor `count` bytes, or `count` columns if `columns` (a tab counts as the columns left to the next stop, and may be taken in part).
    mutating func advance(_ count: Int, columns: Bool, _ end: Int) {
        var remaining = count
        while remaining > 0, state.offset < end {
            if source[state.offset] == 0x09 {
                let toTab = Self.columnsToNextTabStop(column: state.column)
                if columns {
                    state.partiallyConsumedTab = toTab > remaining
                    let step = Self.tabConsumeStep(remaining: remaining, toTab: toTab)
                    state.column += step
                    if !state.partiallyConsumedTab { state.offset += 1 }
                    remaining -= step
                } else {
                    state.partiallyConsumedTab = false
                    state.column += toTab
                    state.offset += 1
                    remaining -= 1
                }
            } else {
                state.partiallyConsumedTab = false
                state.offset += 1
                state.column += 1
                remaining -= 1
            }
        }
    }
}
