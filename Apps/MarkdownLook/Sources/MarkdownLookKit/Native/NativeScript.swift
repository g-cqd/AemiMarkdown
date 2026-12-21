internal import SwiftUI

/// A run of `NativeInline`'s string set below or above the line (`<sub>`, `<sup>`, or math scripts).
@available(macOS 26.0, *)
enum ScriptKey: AttributedStringKey {
    typealias Value = SafeHTML.Script
    static let name = "MarkdownLookKit.script"
}

/// Marks a simple inline math run (`$\alpha \to \beta$`, `$e^{i\pi}$`) so `NativeRichText` renders it
/// in `STIXTwoMath-Regular` dynamically sized to the surrounding paragraph, heading, or table cell.
@available(macOS 26.0, *)
enum MathRunKey: AttributedStringKey {
    typealias Value = Bool
    static let name = "MarkdownLookKit.mathRun"
}

/// Marks a complex inline math run (`$\sqrt{x^2 + y^2}$`, `$\frac{a}{b}$`) whose 2D OpenType `MATH`
/// scene is rasterized at 2× Retina as a template image aligned on the surrounding text baseline.
@available(macOS 26.0, *)
enum InlineMathKey: AttributedStringKey {
    typealias Value = String
    static let name = "MarkdownLookKit.inlineMath"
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
