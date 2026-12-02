internal import SwiftUI

/// A run of `NativeInline`'s string set below or above the line (`<sub>`, `<sup>`).
@available(macOS 26.0, *)
enum ScriptKey: AttributedStringKey {
    typealias Value = SafeHTML.Script
    static let name = "MarkdownLookKit.script"
}

/// Marks a run drawn `offset` points up (down when negative) from its line, which keeps its height: as a page's
/// `line-height: 0` and `position: relative` leave a `sub` or a `sup`.
@available(macOS 26.0, *)
struct ShiftedRun: TextAttribute {
    let offset: CGFloat

    /// The page's `sub` and `sup`: 0.75 em, a `sup` 0.5 of its own size up, a `sub` 0.25 down.
    static func of(_ script: SafeHTML.Script, size: CGFloat) -> (size: CGFloat, run: Self) {
        let own = size * 0.75
        return (own, Self(offset: script == .sup ? own * 0.5 : -own * 0.25))
    }
}
