internal import AemiMath
internal import AppKit
internal import CoreGraphics
internal import Foundation
internal import SwiftUI

/// Builds inline `AttributedString` runs for `$…$` math inside paragraphs, headings, lists, and table cells:
/// - Simple inline expressions (`$e^{i\pi} + 1 = 0$`, `$\alpha \to \beta$`, `$x \in \mathbb{R}^n$`) use
///   `MathRunKey` + `ScriptKey` so `NativeRichText` renders authentic `STIXTwoMath-Regular` glyphs dynamically
///   at the surrounding `PageText` size with crisp baseline-shifted super/subscripts and full text selection.
/// - Complex 2D inline expressions (`$\sqrt{x^2 + y^2}$`, `$\frac{a}{b}$`, matrices, accents) tag `InlineMathKey`
///   so `NativeRichText` embeds a 2× Retina template image laid out by the exact same OpenType `MATH` engine.
@available(macOS 26.0, *)
enum NativeMathInline {
    struct RenderedInline {
        let image: NSImage
        let descent: CGFloat
    }

    static func attributed(_ source: String, link: URL? = nil) -> AttributedString {
        guard let expr = MathParser.parse(source, display: false) else {
            var fallback = AttributedString(source)
            fallback[MathRunKey.self] = true
            if let link { fallback.link = link }
            return fallback
        }
        if needsTwoDimensionalLayout(expr.root) {
            let fallbackText = MathUnicodeRenderer.renderInline(expr)
            var run = AttributedString(fallbackText.isEmpty ? source : fallbackText)
            run[InlineMathKey.self] = source
            run[MathRunKey.self] = true
            if let link { run.link = link }
            return run
        }
        var out = AttributedString()
        append(expr.root, variant: .normal, script: nil, link: link, into: &out)
        return out
    }

    /// Rasterizes a complex inline expression (e.g. `\sqrt{x^2 + y^2}`, `\frac{a}{b}`) into a 2× Retina
    /// template `NSImage` using `NativeMathView.draw` so SwiftUI tints it automatically to match `.foregroundColor`.
    static func renderTemplate(tex: String, pointSize: CGFloat) -> RenderedInline? {
        guard let scene = MathLayout.layout(tex, display: false, measurer: NativeMathFont.measurer) else {
            return nil
        }
        let em = pointSize * 1.06
        let padX: CGFloat = 1.0
        let padY: CGFloat = 0.5
        let logicalW = max(4, ceil(CGFloat(scene.width) * em + 2 * padX))
        let logicalH = max(pointSize, ceil(CGFloat(scene.height) * em + 2 * padY))
        let scale: CGFloat = 2.0
        let pixelW = Int(logicalW * scale)
        let pixelH = Int(logicalH * scale)
        guard pixelW > 0, pixelH > 0,
            let ctx = unsafe CGContext(
                data: nil,
                width: pixelW,
                height: pixelH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(pixelH))
        ctx.scaleBy(x: scale, y: -scale)
        NativeMathView.draw(
            scene: scene,
            in: ctx,
            em: em,
            originX: padX,
            originY: padY,
            inkColor: NSColor.black.cgColor
        )
        guard let cgImage = ctx.makeImage() else { return nil }
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: logicalW, height: logicalH))
        nsImage.isTemplate = true
        let descentPt = max(0, CGFloat(scene.descent) * em + padY - pointSize * 0.12)
        return RenderedInline(image: nsImage, descent: descentPt)
    }

    private static func needsTwoDimensionalLayout(_ node: MathNode) -> Bool {
        switch node {
            case .fraction, .root, .matrix, .accent:
                return true
            case .scripts(let base, let sub, let sup, let limits):
                if limits { return true }
                if needsTwoDimensionalLayout(base) { return true }
                if let sub, needsTwoDimensionalLayout(sub) { return true }
                if let sup, needsTwoDimensionalLayout(sup) { return true }
                return false
            case .row(let children):
                return children.contains(where: needsTwoDimensionalLayout)
            case .delimited(_, _, let body), .styled(_, let body), .displayStyle(_, let body):
                return needsTwoDimensionalLayout(body)
            case .atom, .text, .space:
                return false
        }
    }

    private static func append(
        _ node: MathNode,
        variant: MathStyleVariant,
        script: SafeHTML.Script?,
        link: URL?,
        into out: inout AttributedString
    ) {
        switch node {
            case .atom(let kind, let text, let atomVariant):
                let baseVar = atomVariant != .normal ? atomVariant : variant
                let effective: MathStyleVariant =
                    (kind == .identifier && baseVar == .normal && text.count == 1) ? .italic : baseVar
                let styled = MathSymbols.styledText(text, variant: effective)
                let padL = (kind == .binary || kind == .relation) && !out.characters.isEmpty ? " " : ""
                let padR = (kind == .binary || kind == .relation || kind == .punctuation) ? " " : ""
                appendRun(padL + styled + padR, script: script, link: link, into: &out)
            case .text(let s):
                appendRun(s, script: script, link: link, into: &out)
            case .space(let kind):
                if kind != .negativeThin { appendRun(" ", script: script, link: link, into: &out) }
            case .row(let children):
                appendRow(children, variant: variant, script: script, link: link, into: &out)
            case .scripts(let base, let sub, let sup, _):
                append(base, variant: variant, script: script, link: link, into: &out)
                if let sub { append(sub, variant: variant, script: .sub, link: link, into: &out) }
                if let sup { append(sup, variant: variant, script: .sup, link: link, into: &out) }
            case .styled(let innerVariant, let body):
                append(body, variant: innerVariant, script: script, link: link, into: &out)
            case .displayStyle(_, let body):
                append(body, variant: variant, script: script, link: link, into: &out)
            case .delimited(let open, let close, let body):
                if !open.isEmpty { appendRun(open, script: script, link: link, into: &out) }
                append(body, variant: variant, script: script, link: link, into: &out)
                if !close.isEmpty { appendRun(close, script: script, link: link, into: &out) }
            default:
                let fallback = MathUnicodeRenderer.renderInline(MathExpression(display: false, root: node, source: ""))
                appendRun(fallback, script: script, link: link, into: &out)
        }
    }

    private static func appendRow(
        _ children: [MathNode],
        variant: MathStyleVariant,
        script: SafeHTML.Script?,
        link: URL?,
        into out: inout AttributedString
    ) {
        var prevKind: MathAtomKind?
        for child in children {
            if case .atom(let k, let t, let v) = child, k == .binary,
                prevKind == nil || prevKind == .open || prevKind == .relation || prevKind == .binary
                    || prevKind == .punctuation || prevKind == .bigOperator
            {
                let effective = v != .normal ? v : variant
                appendRun(MathSymbols.styledText(t, variant: effective), script: script, link: link, into: &out)
            } else {
                append(child, variant: variant, script: script, link: link, into: &out)
            }
            if case .atom(let k, _, _) = child { prevKind = k } else { prevKind = .ordinary }
        }
    }

    private static func appendRun(
        _ text: String,
        script: SafeHTML.Script?,
        link: URL?,
        into out: inout AttributedString
    ) {
        guard !text.isEmpty else { return }
        var run = AttributedString(text)
        run[MathRunKey.self] = true
        if let script { run[ScriptKey.self] = script }
        if let link { run.link = link }
        out.append(run)
    }
}
