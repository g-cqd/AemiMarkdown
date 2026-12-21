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
