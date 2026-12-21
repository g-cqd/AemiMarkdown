internal import AemiMath
internal import CoreText
internal import Foundation
internal import SwiftUI

/// Loads OpenType `MATH` table metrics from macOS's built-in `STIXTwoMath.otf` (via `CTFontCopyTable`),
/// falling back gracefully to ``MathFontMetrics/stixTwoDefaults``. Zero external font files required.
@available(macOS 26.0, *)
enum NativeMathFont {
    /// Cached OpenType `MATH` metrics read once from system STIX Two Math.
    static let metrics: MathFontMetrics = loadSystemMetrics()

    /// Resolved font name for math text runs (`STIXTwoMath-Regular` when installed on macOS, else serif).
    static let mathFontName: String? = {
        let font = CTFontCreateWithName("STIXTwoMath-Regular" as CFString, 16, nil)
        let family = CTFontCopyPostScriptName(font) as String
        return family == "STIXTwoMath-Regular" ? family : nil
    }()

    static func font(size: CGFloat, italic: Bool, bold: Bool, isText: Bool) -> Font {
        if isText {
            var base = Font.system(size: size, weight: bold ? .semibold : .regular, design: .serif)
            if italic { base = base.italic() }
            return base
        }
        if let name = mathFontName, !italic, !bold {
            return Font.custom(name, size: size)
        }
        var base = Font.system(size: size, weight: bold ? .semibold : .regular, design: .serif)
        if italic { base = base.italic() }
        return base
    }

    private static func loadSystemMetrics() -> MathFontMetrics {
        let ctFont = CTFontCreateWithName("STIXTwoMath-Regular" as CFString, 16, nil)
        let tag = CTFontTableTag(0x4D41_5448)  // 'MATH'
        guard let cfData = CTFontCopyTable(ctFont, tag, []) else {
            return .stixTwoDefaults
        }
        let data = cfData as Data
        let upem = Int(CTFontGetUnitsPerEm(ctFont))
        return MathFontMetrics.parseOpenTypeMathTable(Array(data), unitsPerEm: upem) ?? .stixTwoDefaults
    }
}

/// Renders a 2D ``MathScene`` laid out by `AemiMath` using SwiftUI `Canvas` with crisp vector
/// fraction bars, radical surds, stretchy delimiters, matrices, and STIX Two Math typography.
@available(macOS 26.0, *)
struct NativeMathView: View {
    let math: NativeMath
    let size: CGFloat

    private var em: CGFloat { size * 1.12 }
    private var padX: CGFloat { size * 0.6 }
    private var padY: CGFloat { size * 0.45 }

    var body: some View {
        let scene = math.scene
        let contentW = max(size, CGFloat(scene.width) * em)
        let contentH = max(size * 1.2, CGFloat(scene.height) * em)
        ScrollView(.horizontal, showsIndicators: false) {
            Canvas { context, _ in
                let originX = padX
                let originY = padY

                // Draw horizontal/vertical rules (fraction bars, overline/underline, norms).
                for rule in scene.rules {
                    let rect = CGRect(
                        x: originX + CGFloat(rule.x) * em,
                        y: originY + CGFloat(rule.y) * em,
                        width: max(1, CGFloat(rule.width) * em),
                        height: max(1, CGFloat(rule.height) * em)
                    )
                    context.fill(Path(rect), with: .foreground)
                }

                // Draw vector polylines (radicals, stretchy parentheses/brackets/braces).
                for poly in scene.polylines where poly.points.count >= 2 {
                    var path = Path()
                    for (idx, pt) in poly.points.enumerated() {
                        let p = CGPoint(x: originX + CGFloat(pt.x) * em, y: originY + CGFloat(pt.y) * em)
                        if idx == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    context.stroke(
                        path,
                        with: .foreground,
                        style: StrokeStyle(
                            lineWidth: max(1, CGFloat(poly.lineWidthEm) * em),
                            lineCap: .round,
                            lineJoin: .round
                        )
                    )
                }

                // Draw math glyph runs positioned on their baseline.
                for run in scene.runs where !run.text.isEmpty {
                    let ptSize = max(8, CGFloat(run.fontSizeEm) * em)
                    let text = Text(run.text)
                        .font(
                            NativeMathFont.font(
                                size: ptSize,
                                italic: run.italic,
                                bold: run.bold,
                                isText: run.isTextFont
                            )
                        )
                        .foregroundStyle(.primary)
                    let resolved = context.resolve(text)
                    let measured = resolved.measure(in: CGSize(width: 10_000, height: 10_000))
                    // Baseline sits ~0.78 of the resolved text height from the top.
                    let topY = originY + CGFloat(run.baselineY) * em - measured.height * 0.78
                    context.draw(
                        resolved,
                        at: CGPoint(x: originX + CGFloat(run.x) * em, y: topY),
                        anchor: .topLeading
                    )
                }
            }
            .frame(width: contentW + 2 * padX, height: contentH + 2 * padY)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(math.source)
    }
}

/// Builds rich inline `AttributedString` runs for inline `$…$` math (italic single-letter variables,
/// STIX Two Math typography, and real raised/lowered `baselineOffset` + scaled fonts for superscripts
/// and subscripts like $e^{i\pi}$, $\mathbb{R}^n$, $\alpha_1 + \beta_2$).
@available(macOS 26.0, *)
enum NativeMathInline {
    private struct RunStyle {
        let size: CGFloat
        let offset: CGFloat
        let italic: Bool
        let bold: Bool
        let isText: Bool
        let link: URL?

        func plain(size: CGFloat? = nil, offset: CGFloat? = nil) -> RunStyle {
            RunStyle(
                size: size ?? self.size,
                offset: offset ?? self.offset,
                italic: false,
                bold: false,
                isText: false,
                link: link
            )
        }
    }

    static func attributed(_ source: String, baseSize: CGFloat = 16, link: URL? = nil) -> AttributedString {
        let base = RunStyle(size: baseSize, offset: 0, italic: false, bold: false, isText: false, link: link)
        guard let expr = MathParser.parse(source, display: false) else {
            var fallback = AttributedString()
            appendRun(source, style: base, into: &fallback)
            return fallback
        }
        var out = AttributedString()
        append(expr.root, variant: .normal, style: base, into: &out)
        return out
    }

    private static func append(
        _ node: MathNode,
        variant: MathStyleVariant,
        style: RunStyle,
        into out: inout AttributedString
    ) {
        switch node {
            case .atom(let kind, let text, let atomVariant):
                let effective = atomVariant != .normal ? atomVariant : variant
                let styled = MathSymbols.styledText(text, variant: effective)
                let padL = (kind == .binary || kind == .relation) && !out.characters.isEmpty ? " " : ""
                let padR = (kind == .binary || kind == .relation || kind == .punctuation) ? " " : ""
                let runStyle = RunStyle(
                    size: style.size,
                    offset: style.offset,
                    italic: kind == .identifier && effective == .normal && text.count == 1,
                    bold: effective == .bold || effective == .boldItalic,
                    isText: kind == .operatorName,
                    link: style.link
                )
                appendRun(padL + styled + padR, style: runStyle, into: &out)
            case .text(let s):
                let textStyle = RunStyle(
                    size: style.size,
                    offset: style.offset,
                    italic: false,
                    bold: false,
                    isText: true,
                    link: style.link
                )
                appendRun(s, style: textStyle, into: &out)
            case .space(let kind):
                if kind != .negativeThin { appendRun(" ", style: style, into: &out) }
            case .row(let children):
                appendRow(children, variant: variant, style: style, into: &out)
            case .scripts(let base, let sub, let sup, _):
                append(base, variant: variant, style: style, into: &out)
                let scriptSize = max(9, style.size * 0.72)
                if let sub {
                    append(
                        sub,
                        variant: variant,
                        style: style.plain(size: scriptSize, offset: style.offset - style.size * 0.20),
                        into: &out
                    )
                }
                if let sup {
                    append(
                        sup,
                        variant: variant,
                        style: style.plain(size: scriptSize, offset: style.offset + style.size * 0.36),
                        into: &out
                    )
                }
            case .styled(let innerVariant, let body):
                append(body, variant: innerVariant, style: style, into: &out)
            case .displayStyle(_, let body):
                append(body, variant: variant, style: style, into: &out)
            case .delimited(let open, let close, let body):
                if !open.isEmpty { appendRun(open, style: style, into: &out) }
                append(body, variant: variant, style: style, into: &out)
                if !close.isEmpty { appendRun(close, style: style, into: &out) }
            default:
                let fallback = MathUnicodeRenderer.renderInline(MathExpression(display: false, root: node, source: ""))
                appendRun(fallback, style: style, into: &out)
        }
    }

    private static func appendRow(
        _ children: [MathNode],
        variant: MathStyleVariant,
        style: RunStyle,
        into out: inout AttributedString
    ) {
        var prevKind: MathAtomKind?
        for child in children {
            if case .atom(let k, let t, let v) = child, k == .binary,
                prevKind == nil || prevKind == .open || prevKind == .relation || prevKind == .binary
                    || prevKind == .punctuation || prevKind == .bigOperator
            {
                let effective = v != .normal ? v : variant
                appendRun(MathSymbols.styledText(t, variant: effective), style: style, into: &out)
            } else {
                append(child, variant: variant, style: style, into: &out)
            }
            if case .atom(let k, _, _) = child { prevKind = k } else { prevKind = .ordinary }
        }
    }

    private static func appendRun(_ text: String, style: RunStyle, into out: inout AttributedString) {
        guard !text.isEmpty else { return }
        var run = AttributedString(text)
        run.font = NativeMathFont.font(size: style.size, italic: style.italic, bold: style.bold, isText: style.isText)
        if style.offset != 0 { run.baselineOffset = style.offset }
        if let link = style.link { run.link = link }
        out.append(run)
    }
}
