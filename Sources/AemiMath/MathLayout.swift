internal import Contracts

/// Pure-Swift TeX / MathML Core box-model layout engine producing a platform-neutral 2D ``MathScene``
/// (em-normalized coordinates: origin `(0, 0)` at top-left of the scene, `+y` downward).
///
/// When given an OpenType `MATH` ``MathFontMeasurer`` (such as CoreText + `STIXTwoMath.otf` on macOS),
/// this matches WebKit's MathML Core renderer: real glyph ink bounding boxes, real `MathVariants`
/// stretchy delimiters `(`, `)`, `{`, `}`, `[`, `]`, real `STIXTwoMath` display `∫` / `∑` and `√`
/// surd glyphs, OpenType italic corrections, and exact `MathConstants` shifts.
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

    /// A single font glyph drawn directly by its OpenType `CGGlyph` ID from the math font (`STIXTwoMath`).
    /// Used for stretched delimiters, display integrals/summations, and radical surds from `MathVariants`.
    public struct GlyphRun: Sendable, Equatable {
        public let x: Double
        public let baselineY: Double
        public let glyphID: UInt16
        public let fontSizeEm: Double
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
    public var glyphs: [GlyphRun]
    public var rules: [Rule]
    public var polylines: [Polyline]

    public var height: Double { ascent + descent }

    public init(
        width: Double = 0,
        ascent: Double = 0,
        descent: Double = 0,
        runs: [TextRun] = [],
        glyphs: [GlyphRun] = [],
        rules: [Rule] = [],
        polylines: [Polyline] = []
    ) {
        self.width = max(0, width)
        self.ascent = max(0, ascent)
        self.descent = max(0, descent)
        self.runs = runs
        self.glyphs = glyphs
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

/// Lay out a ``MathExpression`` into a 2D ``MathScene`` using ``MathFontMeasurer``.
public struct MathLayout: Sendable {
    let measurer: any MathFontMeasurer
    var metrics: MathFontMetrics { measurer.metrics }

    public init(measurer: any MathFontMeasurer) {
        self.measurer = measurer
    }

    public init(metrics: MathFontMetrics = .stixTwoDefaults) {
        self.measurer = FallbackMathFontMeasurer(metrics: metrics)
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
        measurer: any MathFontMeasurer,
        limits: MathLimits = .default
    ) -> MathScene? {
        guard let expr = MathParser.parse(source, display: display, limits: limits) else { return nil }
        return MathLayout(measurer: measurer).layout(expr)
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
        var italicCorrection: Double = 0
        var items: [Placed]

        var height: Double { ascent + descent }

        static let empty = LayoutBox(width: 0, ascent: 0, descent: 0, items: [])
    }

    enum Placed: Sendable {
        case box(x: Double, dy: Double, LayoutBox)
        case run(MathScene.TextRun)
        case glyph(MathScene.GlyphRun)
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
                let m = measurer.measureText(s, italic: false, bold: false, isTextFont: true)
                let run = MathScene.TextRun(
                    x: 0,
                    baselineY: 0,
                    text: s,
                    fontSizeEm: scale,
                    italic: false,
                    bold: false,
                    isTextFont: true
                )
                return LayoutBox(
                    width: m.advanceEm * scale,
                    ascent: m.ascentEm * scale,
                    descent: m.descentEm * scale,
                    items: [.run(run)]
                )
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
        // Large operators (∑, ∫, ∏, ...) in display mode use STIXTwoMath's OpenType `MathVariants`
        // display-operator variant (exact WebKit `RenderMathMLOperator` behavior!).
        if kind == .bigOperator, display,
            let stretched = measurer.stretchVertical(
                symbol: text,
                targetHeightEm: metrics.displayOperatorMinHeight,
                centerOnAxis: true
            )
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
            let padR = 0.14 * scale
            return LayoutBox(
                width: stretched.widthEm * scale + padR,
                ascent: stretched.ascentEm * scale,
                descent: stretched.descentEm * scale,
                italicCorrection: stretched.italicCorrectionEm * scale,
                items: placed
            )
        }

        // Apply Unicode Mathematical Italic directly for single-letter identifiers so STIXTwoMath
        // renders authentic italic math glyphs (`x`, `a`, `b`, `c`, `f`, `n`) with real OpenType italic
        // corrections, matching WebKit's `<mi>` mathematical italic transform!
        let effectiveVariant: MathStyleVariant =
            (kind == .identifier && variant == .normal && text.count == 1) ? .italic : variant
        let styled = MathSymbols.styledText(text, variant: effectiveVariant)
        let bigScale = (kind == .bigOperator && display) ? scale * 1.45 : scale
        let bold = effectiveVariant == .bold || effectiveVariant == .boldItalic
        let isText = kind == .operatorName
        let m = measurer.measureText(styled, italic: false, bold: bold, isTextFont: isText)
        let padL: Double =
            switch kind {
                case .relation: 0.28 * scale
                case .binary: isUnarySign ? 0 : 0.22 * scale
                default: 0
            }
        let padR: Double =
            switch kind {
                case .relation: 0.28 * scale
                case .binary: isUnarySign ? 0.03 * scale : 0.22 * scale
                case .punctuation: 0.18 * scale
                case .operatorName, .bigOperator: 0.16 * scale
                default: 0
            }
        let run = MathScene.TextRun(
            x: padL,
            baselineY: 0,
            text: styled,
            fontSizeEm: bigScale,
            italic: false,
            bold: bold,
            isTextFont: isText
        )
        return LayoutBox(
            width: padL + m.advanceEm * bigScale + padR,
            ascent: m.ascentEm * bigScale,
            descent: m.descentEm * bigScale,
            italicCorrection: m.italicCorrectionEm * bigScale,
            items: [.run(run)]
        )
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
                case .glyph(let g):
                    scene.glyphs.append(
                        MathScene.GlyphRun(
                            x: originX + g.x,
                            baselineY: baselineY + g.baselineY,
                            glyphID: g.glyphID,
                            fontSizeEm: g.fontSizeEm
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
