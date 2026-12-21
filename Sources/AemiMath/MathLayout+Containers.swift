/// Stretchy OpenType `MathVariants` delimiters, fractions, radicals, matrix grids, script attachment, and accents for ``MathLayout``.
extension MathLayout {
    func buildFraction(
        num: MathNode,
        den: MathNode,
        hasRule: Bool,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let innerScale = display ? scale : scale * metrics.scriptPercentScaleDown
        let top = build(num, scale: innerScale, display: false, variant: variant)
        let bot = build(den, scale: innerScale, display: false, variant: variant)
        let pad = 0.12 * scale
        let w = max(top.width, bot.width) + 2 * pad
        let axis = metrics.axisHeight * scale
        let ruleT = hasRule ? metrics.fractionRuleThickness * scale : 0
        let numGap = (display ? metrics.fractionNumDisplayStyleGapMin : metrics.fractionNumeratorGapMin) * scale
        let denGap = (display ? metrics.fractionDenomDisplayStyleGapMin : metrics.fractionDenominatorGapMin) * scale
        let numShift = max(
            (display ? metrics.fractionNumeratorDisplayStyleShiftUp : metrics.fractionNumeratorShiftUp) * scale,
            axis + ruleT / 2 + numGap + top.descent
        )
        let denShift = max(
            (display ? metrics.fractionDenominatorDisplayStyleShiftDown : metrics.fractionDenominatorShiftDown) * scale,
            (ruleT / 2 + denGap + bot.ascent) - axis
        )
        var items: [Placed] = [
            .box(x: (w - top.width) / 2, dy: -numShift, top),
            .box(x: (w - bot.width) / 2, dy: denShift, bot)
        ]
        if hasRule {
            items.append(.rule(.init(x: 0.04 * scale, y: -axis - ruleT / 2, width: w - 0.08 * scale, height: ruleT)))
        }
        return LayoutBox(
            width: w,
            ascent: max(axis + ruleT / 2, numShift + top.ascent),
            descent: max(0, denShift + bot.descent),
            items: items
        )
    }

    func buildRoot(
        index: MathNode?,
        radicand: MathNode,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let inner = build(radicand, scale: scale, display: display, variant: variant)
        let ruleT = metrics.radicalRuleThickness * scale
        let vGap = (display ? metrics.radicalDisplayStyleVerticalGap : metrics.radicalVerticalGap) * scale
        let extraAsc = metrics.radicalExtraAscender * scale
        let targetH = (inner.ascent + inner.descent + vGap + ruleT) / scale

        if let surd = measurer.stretchVertical(symbol: "\u{221A}", targetHeightEm: targetH, centerOnAxis: false) {
            let surdW = surd.widthEm * scale
            let surdH = (surd.ascentEm + surd.descentEm) * scale
            let topBarCenterY = -(inner.ascent + vGap + ruleT / 2)
            let surdTopY = topBarCenterY - ruleT / 2
            let surdBaselineShift = surdTopY + surd.ascentEm * scale
            let surdBotY = surdTopY + surdH
            var idxOffsetX = 0.0
            var items: [Placed] = []
            var asc = -surdTopY + extraAsc
            if let index {
                let idxBox = build(
                    index,
                    scale: scale * metrics.scriptScriptPercentScaleDown,
                    display: false,
                    variant: variant
                )
                let raise = surdH * metrics.radicalDegreeBottomRaisePercent
                let idxDy = surdBotY - raise - idxBox.descent
                let kernAfter = metrics.radicalKernAfterDegree * scale
                let kernBefore = max(0, metrics.radicalKernBeforeDegree * scale)
                idxOffsetX = max(0, kernBefore + idxBox.width + kernAfter)
                items.append(.box(x: kernBefore, dy: idxDy, idxBox))
                asc = max(asc, -idxDy + idxBox.ascent)
            }
            for piece in surd.pieces {
                items.append(
                    .glyph(
                        MathScene.GlyphRun(
                            x: idxOffsetX,
                            baselineY: surdBaselineShift + piece.baselineOffsetEm * scale,
                            glyphID: piece.glyphID,
                            fontSizeEm: scale
                        )
                    )
                )
            }
            let xBody = idxOffsetX + surdW
            let barEnd = xBody + inner.width + 0.06 * scale
            items.append(
                .rule(.init(x: xBody - 0.02 * scale, y: surdTopY, width: barEnd - xBody + 0.02 * scale, height: ruleT))
            )
            items.append(.box(x: xBody, dy: 0, inner))
            return LayoutBox(
                width: barEnd + 0.04 * scale,
                ascent: asc,
                descent: max(inner.descent, surdBotY),
                items: items
            )
        }

        return buildFallbackRoot(index: index, inner: inner, scale: scale, display: display, variant: variant)
    }

    private func buildFallbackRoot(
        index: MathNode?,
        inner: LayoutBox,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let ruleT = metrics.radicalRuleThickness * scale
        let vGap = (display ? metrics.radicalDisplayStyleVerticalGap : metrics.radicalVerticalGap) * scale
        let topY = -(inner.ascent + vGap + ruleT / 2)
        let botY = inner.descent + 0.04 * scale
        let hookW = 0.55 * scale
        var idxOffsetX = 0.0
        var items: [Placed] = []
        var asc = inner.ascent + vGap + ruleT
        if let index {
            let idxBox = build(
                index,
                scale: scale * metrics.scriptScriptPercentScaleDown,
                display: false,
                variant: variant
            )
            idxOffsetX = max(0, idxBox.width - hookW * 0.45)
            let idxDy = -(inner.ascent * 0.55 + idxBox.descent)
            items.append(.box(x: 0, dy: idxDy, idxBox))
            asc = max(asc, -idxDy + idxBox.ascent)
        }
        let x0 = idxOffsetX
        let xBody = x0 + hookW
        let endX = xBody + inner.width + 0.08 * scale
        let poly = MathScene.Polyline(
            points: [
                .init(x: x0 + 0.02 * scale, y: -0.15 * scale),
                .init(x: x0 + hookW * 0.30, y: -0.22 * scale),
                .init(x: x0 + hookW * 0.58, y: botY),
                .init(x: xBody - 0.04 * scale, y: topY),
                .init(x: endX, y: topY)
            ],
            lineWidthEm: ruleT
        )
        items.append(.polyline(poly))
        items.append(.box(x: xBody, dy: 0, inner))
        return LayoutBox(width: endX + 0.04 * scale, ascent: asc, descent: botY, items: items)
    }

    func buildScripts(
        base: MathNode,
        sub: MathNode?,
        sup: MathNode?,
        limits: Bool,
        ctx: StyleContext
    ) -> LayoutBox {
        let baseBox = build(base, scale: ctx.scale, display: ctx.display, variant: ctx.variant)
        let scriptScale = ctx.scale * metrics.scriptPercentScaleDown
        let subBox = sub.map { build($0, scale: scriptScale, display: false, variant: ctx.variant) }
        let supBox = sup.map { build($0, scale: scriptScale, display: false, variant: ctx.variant) }
        if limits && ctx.display {
            let w = max(baseBox.width, subBox?.width ?? 0, supBox?.width ?? 0) + 0.16 * ctx.scale
            var items: [Placed] = [.box(x: (w - baseBox.width) / 2, dy: 0, baseBox)]
            var asc = baseBox.ascent
            var desc = baseBox.descent
            if let supBox {
                let gap = max(
                    metrics.upperLimitGapMin * ctx.scale,
                    metrics.upperLimitBaselineRiseMin * ctx.scale - supBox.descent
                )
                let dy = -(baseBox.ascent + gap + supBox.descent)
                items.append(.box(x: (w - supBox.width) / 2, dy: dy, supBox))
                asc = max(asc, -dy + supBox.ascent)
            }
            if let subBox {
                let gap = max(
                    metrics.lowerLimitGapMin * ctx.scale,
                    metrics.lowerLimitBaselineDropMin * ctx.scale - subBox.ascent
                )
                let dy = baseBox.descent + gap + subBox.ascent
                items.append(.box(x: (w - subBox.width) / 2, dy: dy, subBox))
                desc = max(desc, dy + subBox.descent)
            }
            return LayoutBox(width: w, ascent: asc, descent: desc, items: items)
        }
        // WebKit / OpenType MATH side-script placement (RenderMathMLScripts):
        // - Superscript starts at `baseBox.width` (after italic correction for slanted operators like ∫).
        // - Subscript pulls left by `baseBox.italicCorrection` so `∫_{-\infty}^{\infty}` hugs the lower hook!
        let supX = baseBox.width
        let subX = max(0, baseBox.width - baseBox.italicCorrection)
        var items: [Placed] = [.box(x: 0, dy: 0, baseBox)]
        var asc = baseBox.ascent
        var desc = baseBox.descent
        var rightEdge = baseBox.width
        var supShift = 0.0
        var subShift = 0.0
        if let supBox {
            supShift = max(
                metrics.superscriptShiftUp * ctx.scale,
                baseBox.ascent - metrics.superscriptBaselineDropMax * ctx.scale,
                metrics.superscriptBottomMin * ctx.scale + supBox.descent
            )
        }
        if let subBox {
            subShift = max(
                metrics.subscriptShiftDown * ctx.scale,
                baseBox.descent + metrics.subscriptBaselineDropMin * ctx.scale,
                subBox.ascent - metrics.subscriptTopMax * ctx.scale
            )
        }
        // Enforce `subSuperscriptGapMin` when both scripts are present.
        if let supBox, let subBox {
            let gap = (supShift - supBox.descent) - (-subShift + subBox.ascent)
            let minGap = metrics.subSuperscriptGapMin * ctx.scale
            if gap < minGap {
                let adjust = minGap - gap
                supShift += adjust * 0.5
                subShift += adjust * 0.5
            }
        }
        if let supBox {
            items.append(.box(x: supX, dy: -supShift, supBox))
            asc = max(asc, supShift + supBox.ascent)
            rightEdge = max(rightEdge, supX + supBox.width)
        }
        if let subBox {
            items.append(.box(x: subX, dy: subShift, subBox))
            desc = max(desc, subShift + subBox.descent)
            rightEdge = max(rightEdge, subX + subBox.width)
        }
        return LayoutBox(
            width: rightEdge + metrics.spaceAfterScript * ctx.scale,
            ascent: asc,
            descent: desc,
            items: items
        )
    }

    func buildAccent(
        kind: MathAccentKind,
        base: MathNode,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let baseBox = build(base, scale: scale, display: display, variant: variant)
        let ruleT = metrics.overbarRuleThickness * scale
        switch kind {
            case .overline, .bar:
                let y = -(baseBox.ascent + metrics.overbarVerticalGap * scale)
                let rule = MathScene.Rule(x: 0, y: y - ruleT / 2, width: baseBox.width, height: ruleT)
                return LayoutBox(
                    width: baseBox.width,
                    ascent: baseBox.ascent + metrics.overbarVerticalGap * scale + ruleT,
                    descent: baseBox.descent,
                    items: [.box(x: 0, dy: 0, baseBox), .rule(rule)]
                )
            case .underline:
                let y = baseBox.descent + metrics.underbarVerticalGap * scale
                let rule = MathScene.Rule(x: 0, y: y - ruleT / 2, width: baseBox.width, height: ruleT)
                return LayoutBox(
                    width: baseBox.width,
                    ascent: baseBox.ascent,
                    descent: baseBox.descent + metrics.underbarVerticalGap * scale + ruleT,
                    items: [.box(x: 0, dy: 0, baseBox), .rule(rule)]
                )
            default:
                let mark = accentMark(kind)
                let markMetrics = measurer.measureText(mark, italic: false, bold: false, isTextFont: false)
                let markW = markMetrics.advanceEm * scale * 0.85
                let under = kind == .underbrace
                let dy = under ? (baseBox.descent + 0.35 * scale) : -(baseBox.ascent + 0.08 * scale)
                let run = MathScene.TextRun(
                    x: (baseBox.width - markW) / 2,
                    baselineY: dy,
                    text: mark,
                    fontSizeEm: scale * 0.85,
                    italic: false,
                    bold: false,
                    isTextFont: false
                )
                return LayoutBox(
                    width: max(baseBox.width, markW),
                    ascent: under ? baseBox.ascent : baseBox.ascent + 0.34 * scale,
                    descent: under ? baseBox.descent + 0.38 * scale : baseBox.descent,
                    items: [.box(x: 0, dy: 0, baseBox), .run(run)]
                )
        }
    }

    private func accentMark(_ kind: MathAccentKind) -> String {
        switch kind {
            case .hat, .wideHat: "^"
            case .tilde, .wideTilde: "~"
            case .vec: "\u{2192}"
            case .dot: "\u{02D9}"
            case .ddot: "\u{00A8}"
            case .acute: "\u{00B4}"
            case .grave: "`"
            case .breve: "\u{02D8}"
            case .check: "\u{02C7}"
            case .overbrace: "\u{23DE}"
            case .underbrace: "\u{23DF}"
            case .bar, .overline, .underline: "\u{00AF}"
        }
    }

    func buildMatrix(kind: MathMatrixKind, rows: [[MathNode]], scale: Double, variant: MathStyleVariant) -> LayoutBox {
        let built = rows.map { row in row.map { build($0, scale: scale, display: false, variant: variant) } }
        let colCount = built.map(\.count).max() ?? 0
        guard colCount > 0 else { return .empty }
        var colWidths = Array(repeating: 0.0, count: colCount)
        var rowAsc = Array(repeating: 0.72 * scale, count: built.count)
        var rowDesc = Array(repeating: 0.22 * scale, count: built.count)
        for (r, row) in built.enumerated() {
            for (c, cell) in row.enumerated() {
                colWidths[c] = max(colWidths[c], cell.width)
                rowAsc[r] = max(rowAsc[r], cell.ascent)
                rowDesc[r] = max(rowDesc[r], cell.descent)
            }
        }
        let colGap = 0.72 * scale
        let rowGap = 0.36 * scale
        let totalH =
            (0 ..< built.count).reduce(0.0) { $0 + rowAsc[$1] + rowDesc[$1] }
            + Double(max(0, built.count - 1)) * rowGap
        let totalW = colWidths.reduce(0, +) + Double(max(0, colCount - 1)) * colGap
        let axis = metrics.axisHeight * scale
        let topEdge = -(totalH / 2 + axis)
        var y = topEdge
        var items: [Placed] = []
        for (r, row) in built.enumerated() {
            let rowBaseline = y + rowAsc[r]
            var x = 0.0
            for (c, cell) in row.enumerated() {
                let cellX = kind == .cases || kind == .aligned ? x : x + (colWidths[c] - cell.width) / 2
                items.append(.box(x: cellX, dy: rowBaseline, cell))
                x += colWidths[c] + colGap
            }
            y += rowAsc[r] + rowDesc[r] + rowGap
        }
        let grid = LayoutBox(width: totalW, ascent: max(0, -topEdge), descent: max(0, totalH + topEdge), items: items)
        let (open, close) = kind.delimiters
        return wrapDelimiters(open: open, close: close, around: grid, scale: scale)
    }

    func wrapDelimiters(open: String, close: String, around inner: LayoutBox, scale: Double) -> LayoutBox {
        let axis = metrics.axisHeight * scale
        // Symmetric target height around the math axis (matching TeX/WebKit `\left...\right` formula).
        let halfSpan = max(inner.ascent - axis, inner.descent + axis)
        let targetH = max(inner.height, 2 * halfSpan)
        let lineW = metrics.fractionRuleThickness * scale
        var items: [Placed] = []
        var x = 0.0
        var asc = inner.ascent
        var desc = inner.descent
        if !open.isEmpty {
            let del = delimiterShape(
                open,
                targetH: targetH,
                topY: -inner.ascent,
                bottomY: inner.descent,
                scale: scale,
                lineW: lineW
            )
            items.append(.box(x: x, dy: 0, del))
            x += del.width + 0.08 * scale
            asc = max(asc, del.ascent)
            desc = max(desc, del.descent)
        }
        items.append(.box(x: x, dy: 0, inner))
        x += inner.width
        if !close.isEmpty {
            x += 0.08 * scale
            let del = delimiterShape(
                close,
                targetH: targetH,
                topY: -inner.ascent,
                bottomY: inner.descent,
                scale: scale,
                lineW: lineW
            )
            items.append(.box(x: x, dy: 0, del))
            x += del.width
            asc = max(asc, del.ascent)
            desc = max(desc, del.descent)
        }
        return LayoutBox(width: x, ascent: asc, descent: desc, items: items)
    }

    private func delimiterShape(
        _ symbol: String,
        targetH: Double,
        topY: Double,
        bottomY: Double,
        scale: Double,
        lineW: Double
    ) -> LayoutBox {
        // Prefer real OpenType `STIXTwoMath` `MathVariants` glyphs (13 pre-designed sizes + multi-part assemblies)!
        if let stretched = measurer.stretchVertical(symbol: symbol, targetHeightEm: targetH / scale, centerOnAxis: true)
        {
            let placed = stretched.pieces.map { piece in
                Placed.glyph(
                    MathScene.GlyphRun(
                        x: 0,
                        baselineY: piece.baselineOffsetEm * scale,
                        glyphID: piece.glyphID,
                        fontSizeEm: scale
                    )
                )
            }
            return LayoutBox(
                width: stretched.widthEm * scale,
                ascent: stretched.ascentEm * scale,
                descent: stretched.descentEm * scale,
                items: placed
            )
        }

        // Vector polyline fallback (non-OpenType / Linux)
        let h = bottomY - topY
        if h <= scale * 1.45 {
            let m = measurer.measureText(symbol, italic: false, bold: false, isTextFont: false)
            let run = MathScene.TextRun(
                x: 0,
                baselineY: 0,
                text: symbol,
                fontSizeEm: scale,
                italic: false,
                bold: false,
                isTextFont: false
            )
            return LayoutBox(width: m.advanceEm * scale, ascent: -topY, descent: bottomY, items: [.run(run)])
        }
        let w = 0.34 * scale
        let placed = tallDelimiterGeometry(symbol, width: w, topY: topY, bottomY: bottomY, lineW: lineW)
        return LayoutBox(width: w, ascent: -topY, descent: bottomY, items: placed)
    }

    private func tallDelimiterGeometry(
        _ symbol: String,
        width w: Double,
        topY: Double,
        bottomY: Double,
        lineW: Double
    ) -> [Placed] {
        let h = bottomY - topY
        let midY = (topY + bottomY) / 2
        if symbol == "\u{2016}" {
            return [
                .rule(.init(x: w * 0.25, y: topY, width: lineW, height: h)),
                .rule(.init(x: w * 0.65, y: topY, width: lineW, height: h))
            ]
        }
        guard let pts = tallDelimiterPoints(symbol, width: w, topY: topY, midY: midY, bottomY: bottomY) else {
            return [.rule(.init(x: w * 0.45, y: topY, width: lineW, height: h))]
        }
        return [.polyline(.init(points: pts, lineWidthEm: lineW))]
    }

    private func tallDelimiterPoints(
        _ symbol: String,
        width w: Double,
        topY: Double,
        midY: Double,
        bottomY: Double
    ) -> [MathScene.Polyline.Point]? {
        let h = bottomY - topY
        switch symbol {
            case "(":
                return [
                    .init(x: w * 0.85, y: topY), .init(x: w * 0.30, y: topY + h * 0.18),
                    .init(x: w * 0.15, y: midY), .init(x: w * 0.30, y: bottomY - h * 0.18),
                    .init(x: w * 0.85, y: bottomY)
                ]
            case ")":
                return [
                    .init(x: w * 0.15, y: topY), .init(x: w * 0.70, y: topY + h * 0.18),
                    .init(x: w * 0.85, y: midY), .init(x: w * 0.70, y: bottomY - h * 0.18),
                    .init(x: w * 0.15, y: bottomY)
                ]
            case "[":
                return [
                    .init(x: w * 0.85, y: topY), .init(x: w * 0.20, y: topY),
                    .init(x: w * 0.20, y: bottomY), .init(x: w * 0.85, y: bottomY)
                ]
            case "]":
                return [
                    .init(x: w * 0.15, y: topY), .init(x: w * 0.80, y: topY),
                    .init(x: w * 0.80, y: bottomY), .init(x: w * 0.15, y: bottomY)
                ]
            case "{":
                return [
                    .init(x: w * 0.85, y: topY), .init(x: w * 0.48, y: topY + h * 0.08),
                    .init(x: w * 0.48, y: midY - h * 0.08), .init(x: w * 0.12, y: midY),
                    .init(x: w * 0.48, y: midY + h * 0.08), .init(x: w * 0.48, y: bottomY - h * 0.08),
                    .init(x: w * 0.85, y: bottomY)
                ]
            case "}":
                return [
                    .init(x: w * 0.15, y: topY), .init(x: w * 0.52, y: topY + h * 0.08),
                    .init(x: w * 0.52, y: midY - h * 0.08), .init(x: w * 0.88, y: midY),
                    .init(x: w * 0.52, y: midY + h * 0.08), .init(x: w * 0.52, y: bottomY - h * 0.08),
                    .init(x: w * 0.15, y: bottomY)
                ]
            default:
                return nil
        }
    }
}
