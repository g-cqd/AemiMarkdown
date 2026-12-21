/// Platform-provided glyph metrics & OpenType `MathVariants` provider (implemented with CoreText
/// + `STIXTwoMath-Regular` on Apple platforms, and falling back to heuristic metrics on Linux).
///
/// Mirrors WebKit's `OpenTypeMathData` + `Font::boundsForGlyph` / `widthForGlyph`: every text glyph,
/// large operator (`∫`, `∑`), radical surd (`√`), and stretchy delimiter (`(`, `)`, `{`, `}`, `[`, `]`)
/// is measured from the real font's glyph bounding boxes and `MATH` table `MathVariants`.
public struct MathGlyphMetrics: Sendable, Equatable {
    public let glyphID: UInt16
    /// Horizontal advance in em units.
    public let advanceEm: Double
    /// Ink ascent above the glyph's baseline in em units (`>= 0`).
    public let ascentEm: Double
    /// Ink descent below the glyph's baseline in em units (`>= 0`).
    public let descentEm: Double
    /// Left side bearing of the glyph's ink bbox in em units.
    public let leftBearingEm: Double
    /// OpenType `MathGlyphInfo.MathItalicsCorrectionInfo` in em units.
    public let italicCorrectionEm: Double

    public init(
        glyphID: UInt16,
        advanceEm: Double,
        ascentEm: Double,
        descentEm: Double,
        leftBearingEm: Double = 0,
        italicCorrectionEm: Double = 0
    ) {
        self.glyphID = glyphID
        self.advanceEm = advanceEm
        self.ascentEm = ascentEm
        self.descentEm = descentEm
        self.leftBearingEm = leftBearingEm
        self.italicCorrectionEm = italicCorrectionEm
    }
}

/// A resolved stretched vertical glyph: either a single pre-designed OpenType `MathVariants` size
/// variant glyph (e.g. `STIXTwoMath` has 13 sizes for `(`, `)`, `{`, `}`, 4 sizes for `√`, and display
/// variants for `∑` & `∫`), or a bottom-to-top sequence of `GlyphAssembly` part glyphs.
public struct MathStretchedGlyph: Sendable, Equatable {
    public struct Piece: Sendable, Equatable {
        public let glyphID: UInt16
        /// Baseline offset relative to the stretched box's baseline (`+y` downward in scene coordinates).
        public let baselineOffsetEm: Double

        public init(glyphID: UInt16, baselineOffsetEm: Double) {
            self.glyphID = glyphID
            self.baselineOffsetEm = baselineOffsetEm
        }
    }

    public let pieces: [Piece]
    public let widthEm: Double
    public let ascentEm: Double
    public let descentEm: Double
    public let italicCorrectionEm: Double

    public init(
        pieces: [Piece],
        widthEm: Double,
        ascentEm: Double,
        descentEm: Double,
        italicCorrectionEm: Double = 0
    ) {
        self.pieces = pieces
        self.widthEm = widthEm
        self.ascentEm = ascentEm
        self.descentEm = descentEm
        self.italicCorrectionEm = italicCorrectionEm
    }
}

/// Platform font-measurement interface consumed by ``MathLayout``.
public protocol MathFontMeasurer: Sendable {
    var metrics: MathFontMetrics { get }

    /// Measures an arbitrary math text string at 1 em (returns `(advanceEm, ascentEm, descentEm, italicCorrectionEm)`).
    func measureText(_ text: String, italic: Bool, bold: Bool, isTextFont: Bool) -> MathGlyphMetrics

    /// Resolves a vertical stretchy operator/delimiter/surd (by its Unicode string, e.g. `"("`, `"{"`, `"\u{221A}"`,
    /// `"\u{222B}"`, `"\u{2211}"`) for `targetHeightEm` (in 1-em units) using the font's OpenType `MathVariants`.
    /// Returns `nil` when the font has no variant (triggers vector polyline fallback).
    func stretchVertical(symbol: String, targetHeightEm: Double, centerOnAxis: Bool) -> MathStretchedGlyph?
}

/// Pure-Swift heuristic fallback measurer (used on Linux / when no OpenType MATH font is attached).
public struct FallbackMathFontMeasurer: MathFontMeasurer, Sendable {
    public let metrics: MathFontMetrics

    public init(metrics: MathFontMetrics = .stixTwoDefaults) {
        self.metrics = metrics
    }

    public func measureText(_ text: String, italic: Bool, bold: Bool, isTextFont: Bool) -> MathGlyphMetrics {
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
        return MathGlyphMetrics(
            glyphID: 0,
            advanceEm: total,
            ascentEm: 0.72,
            descentEm: 0.22,
            italicCorrectionEm: italic ? 0.06 : 0
        )
    }

    public func stretchVertical(symbol: String, targetHeightEm: Double, centerOnAxis: Bool) -> MathStretchedGlyph? {
        nil
    }
}
