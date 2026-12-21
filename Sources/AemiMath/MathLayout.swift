internal import Contracts

/// Pure-Swift TeX box-model layout engine producing a platform-neutral 2D ``MathScene`` (em-normalized
/// coordinates: origin `(0, 0)` at left edge on the main math baseline, `+y` downward).
///
/// Mirrors `AemiMermaidLayout` -> `DiagramScene`: the same ``MathScene`` renders into SwiftUI `Canvas`
/// (`NativeMathView`), CoreGraphics `CGContext` (Quick Look thumbnails), or standalone vector `<svg>`.
public struct MathScene: Sendable, Equatable {
    public struct TextRun: Sendable, Equatable {
        public let x: Double
        public let baselineY: Double
        public let text: String
        public let fontSizeEm: Double
        public let italic: Bool
        public let bold: Bool
        public let isTextFont: Bool
    }

    public struct Rule: Sendable, Equatable {
        public let x: Double
        public let y: Double
        public let width: Double
        public let height: Double
    }

    public struct Polyline: Sendable, Equatable {
        public struct Point: Sendable, Equatable {
            public let x: Double
            public let y: Double

            public init(x: Double, y: Double) {
                self.x = x
                self.y = y
            }
        }

        public let points: [Point]
        public let lineWidthEm: Double
    }

    /// Total width in em units (`>= 0`).
    public var width: Double
    /// Distance above the main baseline in em units (`>= 0`).
    public var ascent: Double
    /// Distance below the main baseline in em units (`>= 0`).
    public var descent: Double
    public var runs: [TextRun]
    public var rules: [Rule]
    public var polylines: [Polyline]

    public var height: Double { ascent + descent }

    public init(
        width: Double = 0,
        ascent: Double = 0,
        descent: Double = 0,
        runs: [TextRun] = [],
        rules: [Rule] = [],
        polylines: [Polyline] = []
    ) {
        self.width = max(0, width)
        self.ascent = max(0, ascent)
        self.descent = max(0, descent)
        self.runs = runs
        self.rules = rules
        self.polylines = polylines
    }

    /// Formally verified non-negative dimension clamp for scaled box metrics (integer milliem units).
    @Proof(.realizes, .smt2("clampedExtent"))
    @Spec(
        requires: ["extent >= -1000000", "extent <= 1000000"],
        ensures: ["result >= 0", "implies(extent >= 0, result == extent)", "implies(extent < 0, result == 0)"]
    )
    @inline(never)
    public static func clampedExtent(_ extent: Int) -> Int {
        if extent < 0 { return 0 }
        return extent
    }
}

/// Lay out a ``MathExpression`` into a 2D ``MathScene`` using ``MathFontMetrics``.
public struct MathLayout: Sendable {
    let metrics: MathFontMetrics

    public init(metrics: MathFontMetrics = .stixTwoDefaults) {
        self.metrics = metrics
    }

    public func layout(_ expression: MathExpression) -> MathScene {
        let box = build(expression.root, scale: 1.0, display: expression.display, variant: .normal)
        var scene = MathScene(width: box.width, ascent: box.ascent, descent: box.descent)
        flatten(box, originX: 0, baselineY: box.ascent, into: &scene)
        return scene
    }

    public static func layout(
        _ source: String,
        display: Bool = true,
        metrics: MathFontMetrics = .stixTwoDefaults,
        limits: MathLimits = .default
    ) -> MathScene? {
        guard let expr = MathParser.parse(source, display: display, limits: limits) else { return nil }
        return MathLayout(metrics: metrics).layout(expr)
    }

    struct StyleContext {
        let scale: Double
        let display: Bool
        let variant: MathStyleVariant
    }

    struct LayoutBox: Sendable {
        var width: Double
        var ascent: Double
        var descent: Double
        var items: [Placed]

        var height: Double { ascent + descent }

        static let empty = LayoutBox(width: 0, ascent: 0, descent: 0, items: [])
    }

    enum Placed: Sendable {
        case box(x: Double, dy: Double, LayoutBox)
        case run(MathScene.TextRun)
        case rule(MathScene.Rule)
        case polyline(MathScene.Polyline)
    }

    func build(_ node: MathNode, scale: Double, display: Bool, variant: MathStyleVariant) -> LayoutBox {
        switch node {
            case .atom(let kind, let text, let atomVariant):
                return buildAtom(
                    kind: kind,
                    text: text,
                    variant: atomVariant != .normal ? atomVariant : variant,
                    scale: scale,
                    display: display
                )
            case .text(let s):
                let w = estimateWidth(s, fontSizeEm: scale)
                let run = MathScene.TextRun(
                    x: 0,
                    baselineY: 0,
                    text: s,
                    fontSizeEm: scale,
                    italic: false,
                    bold: false,
                    isTextFont: true
                )
                return LayoutBox(width: w, ascent: scale * 0.72, descent: scale * 0.22, items: [.run(run)])
            case .space(let kind):
                return LayoutBox(width: max(0, kind.emWidth * scale), ascent: 0, descent: 0, items: [])
            case .row(let children):
                return buildRow(children, scale: scale, display: display, variant: variant)
            case .fraction(let num, let den, let hasRule):
                return buildFraction(
                    num: num,
                    den: den,
                    hasRule: hasRule,
                    scale: scale,
                    display: display,
                    variant: variant
                )
            case .root(let index, let radicand):
                return buildRoot(index: index, radicand: radicand, scale: scale, display: display, variant: variant)
            case .scripts(let base, let sub, let sup, let limits):
                return buildScripts(
                    base: base,
                    sub: sub,
                    sup: sup,
                    limits: limits,
                    ctx: StyleContext(scale: scale, display: display, variant: variant)
                )
            case .accent(let kind, let base):
                return buildAccent(kind: kind, base: base, scale: scale, display: display, variant: variant)
            case .delimited(let open, let close, let body):
                return wrapDelimiters(
                    open: open,
                    close: close,
                    around: build(body, scale: scale, display: display, variant: variant),
                    scale: scale
                )
            case .matrix(let kind, let rows):
                return buildMatrix(kind: kind, rows: rows, scale: scale, variant: variant)
            case .styled(let innerVariant, let body):
                return build(body, scale: scale, display: display, variant: innerVariant)
            case .displayStyle(let innerDisplay, let body):
                return build(body, scale: scale, display: innerDisplay, variant: variant)
        }
    }

    private func buildAtom(
        kind: MathAtomKind,
        text: String,
        variant: MathStyleVariant,
        scale: Double,
        display: Bool,
        isUnarySign: Bool = false
    ) -> LayoutBox {
        let styled = MathSymbols.styledText(text, variant: variant)
        let bigScale = (kind == .bigOperator && display) ? scale * 1.45 : scale
        let italic = kind == .identifier && variant == .normal && text.count == 1
        let bold = variant == .bold || variant == .boldItalic
        let w = estimateWidth(styled, fontSizeEm: bigScale)
        let asc = bigScale * (kind == .bigOperator ? 0.85 : 0.72)
        let desc = bigScale * (kind == .bigOperator ? 0.35 : 0.22)
        let padL: Double =
            switch kind {
                case .relation: 0.28 * scale
                case .binary: isUnarySign ? 0 : 0.20 * scale
                default: 0
            }
        let padR: Double =
            switch kind {
                case .relation: 0.28 * scale
                case .binary: isUnarySign ? 0.04 * scale : 0.20 * scale
                case .punctuation: 0.16 * scale
                case .operatorName, .bigOperator: 0.14 * scale
                default: 0
            }
        let run = MathScene.TextRun(
            x: padL,
            baselineY: 0,
            text: styled,
            fontSizeEm: bigScale,
            italic: italic,
            bold: bold,
            isTextFont: kind == .operatorName
        )
        return LayoutBox(width: padL + w + padR, ascent: asc, descent: desc, items: [.run(run)])
    }

    private func buildRow(_ children: [MathNode], scale: Double, display: Bool, variant: MathStyleVariant) -> LayoutBox
    {
        var x = 0.0
        var asc = 0.0
        var desc = 0.0
        var items: [Placed] = []
        var prevKind: MathAtomKind?
        for child in children {
            let b: LayoutBox
            if case .atom(let k, let t, let v) = child, k == .binary,
                prevKind == nil || prevKind == .open || prevKind == .relation || prevKind == .binary
                    || prevKind == .punctuation || prevKind == .bigOperator
            {
                b = buildAtom(
                    kind: k,
                    text: t,
                    variant: v != .normal ? v : variant,
                    scale: scale,
                    display: display,
                    isUnarySign: true
                )
            } else {
                b = build(child, scale: scale, display: display, variant: variant)
            }
            items.append(.box(x: x, dy: 0, b))
            x += b.width
            asc = max(asc, b.ascent)
            desc = max(desc, b.descent)
            if case .atom(let k, _, _) = child { prevKind = k } else { prevKind = .ordinary }
        }
        return LayoutBox(width: x, ascent: asc, descent: desc, items: items)
    }

    private func buildFraction(
        num: MathNode,
        den: MathNode,
        hasRule: Bool,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let innerScale = display ? scale * 0.92 : scale * metrics.scriptPercentScaleDown
        let top = build(num, scale: innerScale, display: false, variant: variant)
        let bot = build(den, scale: innerScale, display: false, variant: variant)
        let w = max(top.width, bot.width) + 0.20 * scale
        let axis = metrics.axisHeight * scale
        let ruleT = hasRule ? metrics.fractionRuleThickness * scale : 0
        let numGap = max(metrics.fractionNumeratorGapMin * scale, 0.10 * scale)
        let denGap = max(metrics.fractionDenominatorGapMin * scale, 0.10 * scale)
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

    private func buildRoot(
        index: MathNode?,
        radicand: MathNode,
        scale: Double,
        display: Bool,
        variant: MathStyleVariant
    ) -> LayoutBox {
        let inner = build(radicand, scale: scale, display: display, variant: variant)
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

    func estimateWidth(_ text: String, fontSizeEm: Double) -> Double {
        var total = 0.0
        for scalar in text.unicodeScalars {
            let factor: Double =
                switch scalar {
                    case " ", ".", ",", ":", ";", "!", "|", "i", "l", "j", "I", "t", "f", "(", ")", "[", "]": 0.34
                    case "m", "w", "M", "W", "\u{2211}", "\u{220F}", "\u{221E}": 0.82
                    case "0" ... "9": 0.54
                    default: scalar.value > 0x2000 ? 0.68 : 0.56
                }
            total += factor
        }
        return total * fontSizeEm
    }

    private func flatten(_ box: LayoutBox, originX: Double, baselineY: Double, into scene: inout MathScene) {
        for item in box.items {
            switch item {
                case .box(let dx, let dy, let child):
                    flatten(child, originX: originX + dx, baselineY: baselineY + dy, into: &scene)
                case .run(let r):
                    scene.runs.append(
                        MathScene.TextRun(
                            x: originX + r.x,
                            baselineY: baselineY + r.baselineY,
                            text: r.text,
                            fontSizeEm: r.fontSizeEm,
                            italic: r.italic,
                            bold: r.bold,
                            isTextFont: r.isTextFont
                        )
                    )
                case .rule(let r):
                    scene.rules.append(
                        MathScene.Rule(x: originX + r.x, y: baselineY + r.y, width: r.width, height: r.height)
                    )
                case .polyline(let p):
                    scene.polylines.append(
                        MathScene.Polyline(
                            points: p.points.map { .init(x: originX + $0.x, y: baselineY + $0.y) },
                            lineWidthEm: p.lineWidthEm
                        )
                    )
            }
        }
    }
}
