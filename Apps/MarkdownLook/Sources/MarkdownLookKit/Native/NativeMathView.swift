internal import AemiMath
internal import AppKit
internal import CoreGraphics
internal import CoreText
internal import Foundation
internal import SwiftUI

/// CoreText + OpenType `MATH` measurer backed by macOS's built-in `STIXTwoMath-Regular` font.
///
/// Mirrors WebKit's `OpenTypeMathData` + `Font::boundsForGlyph` / `widthForGlyph`:
/// - Measures every text run via `CTLine` + `CTFontGetBoundingRectsForGlyphs` at exact glyph precision
/// - Selects pre-designed OpenType `MathVariants` size variants (13 sizes for `(`, `)`, `{`, `}`, 4 sizes for `√`,
///   display variants for `∑` and `∫`) and multi-part `GlyphAssembly` constructions when taller
/// - Reads `MathGlyphInfo.MathItalicsCorrectionInfo` so superscripts and subscripts hug slanted integrals & italics
@available(macOS 26.0, *)
final class CoreTextMathMeasurer: MathFontMeasurer, @unchecked Sendable {
    static let shared = CoreTextMathMeasurer()

    let unitFont: CTFont
    let table: OpenTypeMathTable?
    var metrics: MathFontMetrics { table?.metrics ?? .stixTwoDefaults }
    private let unitSize: CGFloat = 100.0

    init() {
        let font = CTFontCreateWithName("STIXTwoMath-Regular" as CFString, 100.0, nil)
        self.unitFont = font
        let tag = CTFontTableTag(0x4D41_5448)  // 'MATH'
        if let cfData = CTFontCopyTable(font, tag, []) {
            let bytes = Array(cfData as Data)
            let upem = Int(CTFontGetUnitsPerEm(font))
            self.table = OpenTypeMathTable.parse(bytes, unitsPerEm: upem)
        } else {
            self.table = nil
        }
    }

    func font(at size: CGFloat) -> CTFont {
        CTFontCreateCopyWithAttributes(unitFont, size, nil, nil)
    }

    func measureText(_ text: String, italic: Bool, bold: Bool, isTextFont: Bool) -> MathGlyphMetrics {
        guard !text.isEmpty else {
            return MathGlyphMetrics(glyphID: 0, advanceEm: 0, ascentEm: 0, descentEm: 0)
        }
        let ctFont: CTFont
        if isTextFont {
            var desc = CTFontDescriptorCreateWithNameAndSize("Times New Roman" as CFString, unitSize)
            if bold {
                let traits: [CFString: Any] = [kCTFontSymbolicTrait: CTFontSymbolicTraits.boldTrait.rawValue]
                desc = CTFontDescriptorCreateCopyWithAttributes(desc, [kCTFontTraitsAttribute: traits] as CFDictionary)
            }
            ctFont = CTFontCreateWithFontDescriptor(desc, unitSize, nil)
        } else {
            ctFont = unitFont
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: ctFont]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
        let advance = CTLineGetTypographicBounds(line, nil, nil, nil)
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
        let scale = Double(unitSize)
        let asc = max(0.05, Double(bounds.maxY) / scale)
        let desc = max(0.0, Double(-bounds.minY) / scale)

        var gid: UInt16 = 0
        var italicCorr = 0.0
        if !isTextFont, let first = text.unicodeScalars.first, text.unicodeScalars.count == 1 {
            gid = glyphID(for: first)
            italicCorr = table?.italicCorrections[gid] ?? 0
        }
        return MathGlyphMetrics(
            glyphID: gid,
            advanceEm: Double(advance) / scale,
            ascentEm: asc,
            descentEm: desc,
            leftBearingEm: Double(bounds.minX) / scale,
            italicCorrectionEm: italicCorr
        )
    }

    func stretchVertical(symbol: String, targetHeightEm: Double, centerOnAxis: Bool) -> MathStretchedGlyph? {
        guard let table, let scalar = symbol.unicodeScalars.first else { return nil }
        let baseGID = glyphID(for: scalar)
        guard baseGID != 0 else { return nil }
        let (variant, assembly) = table.bestVerticalGlyph(for: baseGID, targetHeightEm: targetHeightEm)
        if let variant {
            return singleVariantGlyph(variant.glyphID, table: table, centerOnAxis: centerOnAxis)
        }
        if let assembly, !assembly.isEmpty {
            return assembledVerticalGlyph(
                parts: assembly,
                targetHeightEm: targetHeightEm,
                minOverlapEm: table.minConnectorOverlapEm,
                centerOnAxis: centerOnAxis
            )
        }
        return nil
    }

    private func singleVariantGlyph(
        _ gid: UInt16,
        table: OpenTypeMathTable,
        centerOnAxis: Bool
    ) -> MathStretchedGlyph {
        let (adv, bbox) = glyphMetrics(gid)
        let scale = Double(unitSize)
        let rawAsc = Double(bbox.maxY) / scale
        let rawDesc = Double(-bbox.minY) / scale
        let rawH = rawAsc + rawDesc
        let axis = table.metrics.axisHeight
        let baselineOffset: Double
        let finalAsc: Double
        let finalDesc: Double
        if centerOnAxis {
            // Center the glyph's ink bbox vertically on the math axis (`y = -axis` in scene coords).
            let rawCenterAboveBaseline = (rawAsc - rawDesc) / 2.0
            // Shift glyph baseline down (+) by `rawCenterAboveBaseline - axis`.
            baselineOffset = rawCenterAboveBaseline - axis
            finalAsc = rawH / 2.0 + axis
            finalDesc = max(0, rawH / 2.0 - axis)
        } else {
            baselineOffset = 0
            finalAsc = max(0, rawAsc)
            finalDesc = max(0, rawDesc)
        }
        return MathStretchedGlyph(
            pieces: [.init(glyphID: gid, baselineOffsetEm: baselineOffset)],
            widthEm: max(0.2, Double(adv) / scale),
            ascentEm: finalAsc,
            descentEm: finalDesc,
            italicCorrectionEm: table.italicCorrections[gid] ?? 0
        )
    }

    private func assembledVerticalGlyph(
        parts: [OpenTypeMathTable.AssemblyPart],
        targetHeightEm: Double,
        minOverlapEm: Double,
        centerOnAxis: Bool
    ) -> MathStretchedGlyph? {
        // Compute minimum number of extender repeats `k` so assembled height >= targetHeightEm.
        var k = 0
        var chosen: [OpenTypeMathTable.AssemblyPart] = []
        while k <= 32 {
            var list: [OpenTypeMathTable.AssemblyPart] = []
            for p in parts {
                if p.isExtender {
                    for _ in 0 ..< k { list.append(p) }
                } else {
                    list.append(p)
                }
            }
            if !list.isEmpty {
                let h = totalAssemblyHeight(list, overlap: minOverlapEm)
                chosen = list
                if h >= targetHeightEm { break }
            }
            k += 1
        }
        guard !chosen.isEmpty else { return nil }

        // Stack parts from bottom to top, computing exact overlap so total height fits tightly.
        let maxW = chosen.map { Double(glyphMetrics($0.glyphID).advance) / Double(unitSize) }.max() ?? 0.4
        var totalH = 0.0
        var yFromBottom: [Double] = []
        for (idx, part) in chosen.enumerated() {
            if idx == 0 {
                yFromBottom.append(0)
                totalH = part.fullAdvanceEm
            } else {
                let prev = chosen[idx - 1]
                let overlap = max(minOverlapEm, min(prev.endConnectorEm, part.startConnectorEm))
                let y = totalH - overlap
                yFromBottom.append(y)
                totalH = y + part.fullAdvanceEm
            }
        }
        let axis = metrics.axisHeight
        let asc = centerOnAxis ? (totalH / 2.0 + axis) : totalH
        let desc = centerOnAxis ? max(0, totalH / 2.0 - axis) : 0
        // Bottom of assembly sits at `y = +desc` (below baseline); part `i`'s bottom is at `desc - yFromBottom[i]`.
        let scale = Double(unitSize)
        let pieces: [MathStretchedGlyph.Piece] = chosen.enumerated()
            .map { idx, part in
                let (_, bbox) = glyphMetrics(part.glyphID)
                let partMinY = Double(bbox.minY) / scale  // signed distance from glyph baseline to glyph bottom
                // Place glyph so its bottom sits at `desc - yFromBottom[idx]`:
                // In downward-y coordinates: glyphBottomY = baselineY - partMinY => baselineY = (desc - yFromBottom[idx]) + partMinY.
                let baselineOffset = (desc - yFromBottom[idx]) + partMinY
                return MathStretchedGlyph.Piece(glyphID: part.glyphID, baselineOffsetEm: baselineOffset)
            }
        return MathStretchedGlyph(pieces: pieces, widthEm: maxW, ascentEm: asc, descentEm: desc)
    }

    private func totalAssemblyHeight(_ parts: [OpenTypeMathTable.AssemblyPart], overlap: Double) -> Double {
        var total = 0.0
        for (idx, part) in parts.enumerated() {
            if idx == 0 {
                total = part.fullAdvanceEm
            } else {
                let prev = parts[idx - 1]
                let ov = max(overlap, min(prev.endConnectorEm, part.startConnectorEm))
                total += part.fullAdvanceEm - ov
            }
        }
        return total
    }

    private func glyphID(for scalar: UnicodeScalar) -> UInt16 {
        let utf16 = Array(String(scalar).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        let ok = utf16.withUnsafeBufferPointer { chars in
            glyphs.withUnsafeMutableBufferPointer { out in
                guard let cBase = chars.baseAddress, let oBase = out.baseAddress else { return false }
                return unsafe CTFontGetGlyphsForCharacters(unitFont, cBase, oBase, utf16.count)
            }
        }
        return ok ? glyphs[0] : 0
    }

    private func glyphMetrics(_ gid: UInt16) -> (advance: CGFloat, bbox: CGRect) {
        var g = CGGlyph(gid)
        var adv = CGSize.zero
        var rect = CGRect.zero
        withUnsafePointer(to: &g) { ptr in
            _ = withUnsafeMutablePointer(to: &adv) { aPtr in
                unsafe CTFontGetAdvancesForGlyphs(unitFont, .horizontal, ptr, aPtr, 1)
            }
            _ = withUnsafeMutablePointer(to: &rect) { rPtr in
                unsafe CTFontGetBoundingRectsForGlyphs(unitFont, .horizontal, ptr, rPtr, 1)
            }
        }
        return (adv.width, rect)
    }
}

/// Loads OpenType `MATH` table metrics & CoreText measurer backed by macOS's built-in `STIXTwoMath.otf`.
@available(macOS 26.0, *)
enum NativeMathFont {
    static var measurer: any MathFontMeasurer { CoreTextMathMeasurer.shared }
    static var metrics: MathFontMetrics { CoreTextMathMeasurer.shared.metrics }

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
}

/// Renders a 2D ``MathScene`` directly through CoreGraphics (`CGContext` + `CTFontDrawGlyphs` + `CTLineDraw`)
/// inside a SwiftUI `Canvas`, matching WebKit MathML Core's exact baseline alignment, real OpenType `STIXTwoMath`
/// `MathVariants` glyphs, and crisp vector rules with zero WebView overhead and zero external dependencies.
@available(macOS 26.0, *)
struct NativeMathView: View {
    @Environment(\.colorScheme) private var colorScheme
    let math: NativeMath
    let size: CGFloat

    private var em: CGFloat { size * 1.20 }
    private var padX: CGFloat { size * 0.65 }
    private var padY: CGFloat { size * 0.50 }

    var body: some View {
        let scene = math.scene
        let contentW = max(size, CGFloat(scene.width) * em)
        let contentH = max(size * 1.2, CGFloat(scene.height) * em)
        let inkColor: NSColor = colorScheme == .dark ? .labelColor : .labelColor
        ScrollView(.horizontal, showsIndicators: false) {
            Canvas { context, _ in
                context.withCGContext { cg in
                    draw(scene: scene, in: cg, inkColor: inkColor.cgColor)
                }
            }
            .frame(width: contentW + 2 * padX, height: contentH + 2 * padY)
            .frame(minWidth: contentW + 2 * padX)
        }
        .defaultScrollAnchor(.center)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(math.source)
    }

    private func draw(scene: MathScene, in cg: CGContext, inkColor: CGColor) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.setFillColor(inkColor)
        cg.setStrokeColor(inkColor)
        cg.setShouldAntialias(true)
        cg.setAllowsAntialiasing(true)
        cg.setShouldSmoothFonts(true)

        let originX = padX
        let originY = padY
        let measurer = CoreTextMathMeasurer.shared

        // 1. Rules (fraction bars, radical vinculum, overlines/underlines)
        for rule in scene.rules {
            let rect = CGRect(
                x: originX + CGFloat(rule.x) * em,
                y: originY + CGFloat(rule.y) * em,
                width: max(1, CGFloat(rule.width) * em),
                height: max(1, CGFloat(rule.height) * em)
            )
            cg.fill(rect)
        }

        // 2. Fallback polylines (only emitted if a delimiter/surd had no OpenType variant)
        for poly in scene.polylines where poly.points.count >= 2 {
            cg.beginPath()
            for (idx, pt) in poly.points.enumerated() {
                let p = CGPoint(x: originX + CGFloat(pt.x) * em, y: originY + CGFloat(pt.y) * em)
                if idx == 0 { cg.move(to: p) } else { cg.addLine(to: p) }
            }
            cg.setLineWidth(max(1, CGFloat(poly.lineWidthEm) * em))
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.strokePath()
        }

        // SwiftUI Canvas CGContext has flipped (+y downward) coordinates, while CoreText draws
        // glyphs in standard (+y upward) coordinates. Flip locally per glyph/text run with exact baseline!
        // 3. Direct OpenType MathVariants glyphs (`STIXTwoMath` stretchy delimiters, display ∫/∑, √ surds)
        for g in scene.glyphs {
            let ptSize = max(8, CGFloat(g.fontSizeEm) * em)
            let ctFont = measurer.font(at: ptSize)
            let x = originX + CGFloat(g.x) * em
            let baselineY = originY + CGFloat(g.baselineY) * em
            cg.saveGState()
            cg.translateBy(x: x, y: baselineY)
            cg.scaleBy(x: 1, y: -1)
            var glyph = CGGlyph(g.glyphID)
            var pos = CGPoint.zero
            withUnsafePointer(to: &glyph) { gPtr in
                withUnsafePointer(to: &pos) { pPtr in
                    unsafe CTFontDrawGlyphs(ctFont, gPtr, pPtr, 1, cg)
                }
            }
            cg.restoreGState()
        }

        // 4. Text runs drawn at exact CoreText typographic baseline (zero 0.78 height heuristic!)
        for run in scene.runs where !run.text.isEmpty {
            let ptSize = max(8, CGFloat(run.fontSizeEm) * em)
            let ctFont: CTFont
            if run.isTextFont {
                var desc = CTFontDescriptorCreateWithNameAndSize("Times New Roman" as CFString, ptSize)
                if run.bold {
                    let traits: [CFString: Any] = [kCTFontSymbolicTrait: CTFontSymbolicTraits.boldTrait.rawValue]
                    desc = CTFontDescriptorCreateCopyWithAttributes(
                        desc,
                        [kCTFontTraitsAttribute: traits] as CFDictionary
                    )
                }
                ctFont = CTFontCreateWithFontDescriptor(desc, ptSize, nil)
            } else {
                ctFont = measurer.font(at: ptSize)
            }
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: ctFont,
                kCTForegroundColorAttributeName: inkColor
            ]
            let attrStr = CFAttributedStringCreate(nil, run.text as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(attrStr)
            let x = originX + CGFloat(run.x) * em
            let baselineY = originY + CGFloat(run.baselineY) * em
            cg.saveGState()
            cg.translateBy(x: x, y: baselineY)
            cg.scaleBy(x: 1, y: -1)
            cg.textPosition = .zero
            CTLineDraw(line, cg)
            cg.restoreGState()
        }
    }
}

/// Builds rich inline `AttributedString` runs for inline `$…$` math using authentic Unicode Mathematical
/// Italic glyphs from `STIXTwoMath-Regular` and real raised/lowered `baselineOffset` + scaled fonts for
/// superscripts and subscripts.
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
                let baseVar = atomVariant != .normal ? atomVariant : variant
                let effective: MathStyleVariant =
                    (kind == .identifier && baseVar == .normal && text.count == 1) ? .italic : baseVar
                let styled = MathSymbols.styledText(text, variant: effective)
                let padL = (kind == .binary || kind == .relation) && !out.characters.isEmpty ? " " : ""
                let padR = (kind == .binary || kind == .relation || kind == .punctuation) ? " " : ""
                let runStyle = RunStyle(
                    size: style.size,
                    offset: style.offset,
                    italic: false,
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
            case .root(let index, let radicand):
                if let index {
                    let idxSize = max(8, style.size * 0.62)
                    append(
                        index,
                        variant: variant,
                        style: style.plain(size: idxSize, offset: style.offset + style.size * 0.36),
                        into: &out
                    )
                }
                appendRun("\u{221A}(", style: style, into: &out)
                append(radicand, variant: variant, style: style, into: &out)
                appendRun(")", style: style, into: &out)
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
