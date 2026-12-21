/// Stretchy vector delimiters, matrix grids, and accents for ``MathLayout``.
extension MathLayout {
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
            let w = max(baseBox.width, subBox?.width ?? 0, supBox?.width ?? 0) + 0.18 * ctx.scale
            var items: [Placed] = [.box(x: (w - baseBox.width) / 2, dy: 0, baseBox)]
            var asc = baseBox.ascent
            var desc = baseBox.descent
            if let supBox {
                let dy = -(baseBox.ascent + metrics.upperLimitGapMin * ctx.scale + supBox.descent)
                items.append(.box(x: (w - supBox.width) / 2, dy: dy, supBox))
                asc = max(asc, -dy + supBox.ascent)
            }
            if let subBox {
                let dy = baseBox.descent + metrics.lowerLimitGapMin * ctx.scale + subBox.ascent
                items.append(.box(x: (w - subBox.width) / 2, dy: dy, subBox))
                desc = max(desc, dy + subBox.descent)
            }
            return LayoutBox(width: w, ascent: asc, descent: desc, items: items)
        }
        let xScript = baseBox.width + 0.03 * ctx.scale
        var items: [Placed] = [.box(x: 0, dy: 0, baseBox)]
        var asc = baseBox.ascent
        var desc = baseBox.descent
        var scriptW = 0.0
        if let supBox {
            let supShift = max(metrics.superscriptShiftUp * ctx.scale, baseBox.ascent - 0.25 * ctx.scale)
            items.append(.box(x: xScript, dy: -supShift, supBox))
            asc = max(asc, supShift + supBox.ascent)
            scriptW = max(scriptW, supBox.width)
        }
        if let subBox {
            let subShift = max(metrics.subscriptShiftDown * ctx.scale, baseBox.descent + 0.06 * ctx.scale)
            items.append(.box(x: xScript, dy: subShift, subBox))
            desc = max(desc, subShift + subBox.descent)
            scriptW = max(scriptW, subBox.width)
        }
        return LayoutBox(width: xScript + scriptW, ascent: asc, descent: desc, items: items)
    }

    func buildAccent(
        kind: MathAccentKind,
        base: MathNode,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let baseBox = build(base, scale: scale, display: display, variant: variant)
        let ruleT = metrics.fractionRuleThickness * scale
        switch kind {
            case .overline, .bar:
                let y = -(baseBox.ascent + 0.10 * scale)
                let rule = MathScene.Rule(x: 0, y: y - ruleT / 2, width: baseBox.width, height: ruleT)
                return LayoutBox(
                    width: baseBox.width,
                    ascent: baseBox.ascent + 0.10 * scale + ruleT,
                    descent: baseBox.descent,
                    items: [.box(x: 0, dy: 0, baseBox), .rule(rule)]
                )
            case .underline:
                let y = baseBox.descent + 0.10 * scale
                let rule = MathScene.Rule(x: 0, y: y - ruleT / 2, width: baseBox.width, height: ruleT)
                return LayoutBox(
                    width: baseBox.width,
                    ascent: baseBox.ascent,
                    descent: baseBox.descent + 0.10 * scale + ruleT,
                    items: [.box(x: 0, dy: 0, baseBox), .rule(rule)]
                )
            default:
                let mark = accentMark(kind)
                let markW = estimateWidth(mark, fontSizeEm: scale * 0.8)
                let under = kind == .underbrace
                let dy = under ? (baseBox.descent + 0.35 * scale) : -(baseBox.ascent + 0.08 * scale)
                let run = MathScene.TextRun(
                    x: (baseBox.width - markW) / 2,
                    baselineY: dy,
                    text: mark,
                    fontSizeEm: scale * 0.8,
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
        let colGap = 0.65 * scale
        let rowGap = 0.35 * scale
        let totalH =
            (0 ..< built.count).reduce(0.0) { $0 + rowAsc[$1] + rowDesc[$1] }
            + Double(max(0, built.count - 1)) * rowGap
        let totalW = colWidths.reduce(0, +) + Double(max(0, colCount - 1)) * colGap
        let topEdge = -(totalH / 2 + metrics.axisHeight * scale)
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
        let totalH = inner.height
        let lineW = metrics.fractionRuleThickness * scale
        var items: [Placed] = []
        var x = 0.0
        if !open.isEmpty {
            let del = delimiterShape(open, topY: -inner.ascent, bottomY: inner.descent, scale: scale, lineW: lineW)
            items.append(.box(x: x, dy: 0, del))
            x += del.width + 0.06 * scale
        }
        items.append(.box(x: x, dy: 0, inner))
        x += inner.width
        if !close.isEmpty {
            x += 0.06 * scale
            let del = delimiterShape(close, topY: -inner.ascent, bottomY: inner.descent, scale: scale, lineW: lineW)
            items.append(.box(x: x, dy: 0, del))
            x += del.width
        }
        let asc = max(inner.ascent, totalH / 2 + metrics.axisHeight * scale * 0.5)
        let desc = max(inner.descent, totalH - asc)
        return LayoutBox(width: x, ascent: asc, descent: desc, items: items)
    }

    private func delimiterShape(
        _ symbol: String,
        topY: Double,
        bottomY: Double,
        scale: Double,
        lineW: Double
    ) -> LayoutBox {
        let h = bottomY - topY
        if h <= scale * 1.45 {
            let w = estimateWidth(symbol, fontSizeEm: scale)
            let run = MathScene.TextRun(
                x: 0,
                baselineY: 0,
                text: symbol,
                fontSizeEm: scale,
                italic: false,
                bold: false,
                isTextFont: false
            )
            return LayoutBox(width: w, ascent: -topY, descent: bottomY, items: [.run(run)])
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
