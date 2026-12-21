/// OpenType `MATH` table metrics, italic corrections, and `MathVariants` glyph constructions
/// (ISO/IEC 14496-22 §OpenType MATH table — the exact data source WebKit's `OpenTypeMathData`
/// reads from macOS's built-in `STIXTwoMath.otf`).
public struct MathFontMetrics: Sendable, Equatable {
    public var unitsPerEm: Double
    public var scriptPercentScaleDown: Double
    public var scriptScriptPercentScaleDown: Double
    public var displayOperatorMinHeight: Double
    public var axisHeight: Double
    public var accentBaseHeight: Double
    public var subscriptShiftDown: Double
    public var subscriptTopMax: Double
    public var subscriptBaselineDropMin: Double
    public var superscriptShiftUp: Double
    public var superscriptShiftUpCramped: Double
    public var superscriptBottomMin: Double
    public var superscriptBaselineDropMax: Double
    public var subSuperscriptGapMin: Double
    public var spaceAfterScript: Double
    public var upperLimitGapMin: Double
    public var upperLimitBaselineRiseMin: Double
    public var lowerLimitGapMin: Double
    public var lowerLimitBaselineDropMin: Double
    public var fractionNumeratorShiftUp: Double
    public var fractionNumeratorDisplayStyleShiftUp: Double
    public var fractionDenominatorShiftDown: Double
    public var fractionDenominatorDisplayStyleShiftDown: Double
    public var fractionNumeratorGapMin: Double
    public var fractionNumDisplayStyleGapMin: Double
    public var fractionRuleThickness: Double
    public var fractionDenominatorGapMin: Double
    public var fractionDenomDisplayStyleGapMin: Double
    public var overbarVerticalGap: Double
    public var overbarRuleThickness: Double
    public var underbarVerticalGap: Double
    public var underbarRuleThickness: Double
    public var radicalVerticalGap: Double
    public var radicalDisplayStyleVerticalGap: Double
    public var radicalRuleThickness: Double
    public var radicalExtraAscender: Double
    public var radicalKernBeforeDegree: Double
    public var radicalKernAfterDegree: Double
    public var radicalDegreeBottomRaisePercent: Double

    /// Exact STIX Two Math OpenType `MATH` constants (normalized in em units).
    public static let stixTwoDefaults = MathFontMetrics(
        unitsPerEm: 1000,
        scriptPercentScaleDown: 0.70,
        scriptScriptPercentScaleDown: 0.55,
        displayOperatorMinHeight: 1.80,
        axisHeight: 0.258,
        accentBaseHeight: 0.480,
        subscriptShiftDown: 0.210,
        subscriptTopMax: 0.368,
        subscriptBaselineDropMin: 0.160,
        superscriptShiftUp: 0.360,
        superscriptShiftUpCramped: 0.252,
        superscriptBottomMin: 0.120,
        superscriptBaselineDropMax: 0.230,
        subSuperscriptGapMin: 0.150,
        spaceAfterScript: 0.040,
        upperLimitGapMin: 0.135,
        upperLimitBaselineRiseMin: 0.300,
        lowerLimitGapMin: 0.135,
        lowerLimitBaselineDropMin: 0.670,
        fractionNumeratorShiftUp: 0.585,
        fractionNumeratorDisplayStyleShiftUp: 0.640,
        fractionDenominatorShiftDown: 0.585,
        fractionDenominatorDisplayStyleShiftDown: 0.640,
        fractionNumeratorGapMin: 0.068,
        fractionNumDisplayStyleGapMin: 0.150,
        fractionRuleThickness: 0.068,
        fractionDenominatorGapMin: 0.068,
        fractionDenomDisplayStyleGapMin: 0.150,
        overbarVerticalGap: 0.175,
        overbarRuleThickness: 0.068,
        underbarVerticalGap: 0.175,
        underbarRuleThickness: 0.068,
        radicalVerticalGap: 0.085,
        radicalDisplayStyleVerticalGap: 0.170,
        radicalRuleThickness: 0.068,
        radicalExtraAscender: 0.078,
        radicalKernBeforeDegree: 0.065,
        radicalKernAfterDegree: -0.335,
        radicalDegreeBottomRaisePercent: 0.55
    )

    /// Parses OpenType 1.9 `MathConstants` directly from a raw `MATH` table buffer (big-endian) and `unitsPerEm`.
    /// Uses the exact ISO/IEC 14496-22 record offsets (51 `MathValueRecord`s starting at offset +8).
    public static func parseOpenTypeMathTable(_ bytes: [UInt8], unitsPerEm: Int) -> MathFontMetrics? {
        guard unitsPerEm > 0, bytes.count >= 10 else { return nil }
        guard readUInt16(bytes, at: 0) == 1, readUInt16(bytes, at: 2) == 0 else { return nil }
        let cOff = Int(readUInt16(bytes, at: 4))
        guard cOff >= 10, cOff + 214 <= bytes.count else { return nil }
        let upem = Double(unitsPerEm)

        func s16(_ rel: Int) -> Double { Double(readInt16(bytes, at: cOff + rel)) }
        func u16(_ rel: Int) -> Double { Double(readUInt16(bytes, at: cOff + rel)) }
        func rec(_ rel: Int) -> Double { Double(readInt16(bytes, at: cOff + rel)) / upem }

        return MathFontMetrics(
            unitsPerEm: upem,
            scriptPercentScaleDown: max(0.45, min(0.85, s16(0) / 100.0)),
            scriptScriptPercentScaleDown: max(0.35, min(0.75, s16(2) / 100.0)),
            displayOperatorMinHeight: max(1.2, u16(6) / upem),
            axisHeight: max(0.15, rec(12)),
            accentBaseHeight: max(0.30, rec(16)),
            subscriptShiftDown: max(0.10, rec(24)),
            subscriptTopMax: max(0.20, rec(28)),
            subscriptBaselineDropMin: max(0.05, rec(32)),
            superscriptShiftUp: max(0.20, rec(36)),
            superscriptShiftUpCramped: max(0.15, rec(40)),
            superscriptBottomMin: max(0.05, rec(44)),
            superscriptBaselineDropMax: max(0.10, rec(48)),
            subSuperscriptGapMin: max(0.08, rec(52)),
            spaceAfterScript: max(0.0, rec(60)),
            upperLimitGapMin: max(0.06, rec(64)),
            upperLimitBaselineRiseMin: max(0.15, rec(68)),
            lowerLimitGapMin: max(0.06, rec(72)),
            lowerLimitBaselineDropMin: max(0.30, rec(76)),
            fractionNumeratorShiftUp: max(0.30, rec(120)),
            fractionNumeratorDisplayStyleShiftUp: max(0.45, rec(124)),
            fractionDenominatorShiftDown: max(0.30, rec(128)),
            fractionDenominatorDisplayStyleShiftDown: max(0.45, rec(132)),
            fractionNumeratorGapMin: max(0.04, rec(136)),
            fractionNumDisplayStyleGapMin: max(0.08, rec(140)),
            fractionRuleThickness: max(0.04, rec(144)),
            fractionDenominatorGapMin: max(0.04, rec(148)),
            fractionDenomDisplayStyleGapMin: max(0.08, rec(152)),
            overbarVerticalGap: max(0.06, rec(164)),
            overbarRuleThickness: max(0.04, rec(168)),
            underbarVerticalGap: max(0.06, rec(176)),
            underbarRuleThickness: max(0.04, rec(180)),
            radicalVerticalGap: max(0.05, rec(188)),
            radicalDisplayStyleVerticalGap: max(0.08, rec(192)),
            radicalRuleThickness: max(0.04, rec(196)),
            radicalExtraAscender: max(0.04, rec(200)),
            radicalKernBeforeDegree: rec(204),
            radicalKernAfterDegree: rec(208),
            radicalDegreeBottomRaisePercent: max(0.2, min(0.9, s16(212) / 100.0))
        )
    }

    static func readUInt16(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
    }

    static func readInt16(_ bytes: [UInt8], at offset: Int) -> Int16 {
        Int16(bitPattern: readUInt16(bytes, at: offset))
    }
}

/// Parsed OpenType `MathGlyphInfo` (italic corrections) and `MathVariants` (vertical size variants
/// and multi-part glyph assemblies for `(`, `)`, `{`, `}`, `[`, `]`, `∑`, `∫`, `√`, etc.) — matching
/// WebKit's `OpenTypeMathData::getMathVariants` and `OpenTypeMathData::getItalicCorrection`.
public struct OpenTypeMathTable: Sendable, Equatable {
    public struct SizeVariant: Sendable, Equatable {
        public let glyphID: UInt16
        public let advanceEm: Double
    }

    public struct AssemblyPart: Sendable, Equatable {
        public let glyphID: UInt16
        public let startConnectorEm: Double
        public let endConnectorEm: Double
        public let fullAdvanceEm: Double
        public let isExtender: Bool
    }

    public struct GlyphConstruction: Sendable, Equatable {
        public let variants: [SizeVariant]
        public let assemblyItalicCorrectionEm: Double
        public let assemblyParts: [AssemblyPart]
    }

    public let metrics: MathFontMetrics
    public let minConnectorOverlapEm: Double
    public let italicCorrections: [UInt16: Double]
    public let verticalConstructions: [UInt16: GlyphConstruction]

    public static func parse(_ bytes: [UInt8], unitsPerEm: Int) -> OpenTypeMathTable? {
        guard let metrics = MathFontMetrics.parseOpenTypeMathTable(bytes, unitsPerEm: unitsPerEm) else { return nil }
        let upem = Double(unitsPerEm)
        let glyphInfoOffset = Int(MathFontMetrics.readUInt16(bytes, at: 6))
        let variantsOffset = Int(MathFontMetrics.readUInt16(bytes, at: 8))

        let italics = parseItalicCorrections(bytes, glyphInfoOffset: glyphInfoOffset, upem: upem)
        let (minOverlap, verticals) = parseVerticalVariants(bytes, variantsOffset: variantsOffset, upem: upem)
        return OpenTypeMathTable(
            metrics: metrics,
            minConnectorOverlapEm: minOverlap,
            italicCorrections: italics,
            verticalConstructions: verticals
        )
    }

    /// Selects the smallest vertical size variant of `glyphID` whose advance reaches `targetHeightEm`,
    /// or returns the multi-part `assemblyParts` when taller than the largest pre-designed variant.
    public func bestVerticalGlyph(
        for glyphID: UInt16,
        targetHeightEm: Double
    ) -> (variant: SizeVariant?, assembly: [AssemblyPart]?) {
        guard let construction = verticalConstructions[glyphID] else { return (nil, nil) }
        for variant in construction.variants where variant.advanceEm >= targetHeightEm {
            return (variant, nil)
        }
        if !construction.assemblyParts.isEmpty {
            return (nil, construction.assemblyParts)
        }
        return (construction.variants.last, nil)
    }

    private static func parseItalicCorrections(
        _ bytes: [UInt8],
        glyphInfoOffset: Int,
        upem: Double
    ) -> [UInt16: Double] {
        guard glyphInfoOffset >= 10, glyphInfoOffset + 8 <= bytes.count else { return [:] }
        let icRel = Int(MathFontMetrics.readUInt16(bytes, at: glyphInfoOffset))
        guard icRel > 0 else { return [:] }
        let icOff = glyphInfoOffset + icRel
        guard icOff + 4 <= bytes.count else { return [:] }
        let covRel = Int(MathFontMetrics.readUInt16(bytes, at: icOff))
        let count = Int(MathFontMetrics.readUInt16(bytes, at: icOff + 2))
        guard covRel > 0, icOff + 4 + count * 4 <= bytes.count else { return [:] }
        let glyphs = readCoverage(bytes, at: icOff + covRel)
        let n = min(count, glyphs.count)
        var map: [UInt16: Double] = [:]
        map.reserveCapacity(n)
        for i in 0 ..< n {
            let val = Double(MathFontMetrics.readInt16(bytes, at: icOff + 4 + i * 4)) / upem
            if val != 0 { map[glyphs[i]] = val }
        }
        return map
    }

    private static func parseVerticalVariants(
        _ bytes: [UInt8],
        variantsOffset: Int,
        upem: Double
    ) -> (Double, [UInt16: GlyphConstruction]) {
        guard variantsOffset >= 10, variantsOffset + 10 <= bytes.count else { return (0.1, [:]) }
        let minOv = Double(MathFontMetrics.readUInt16(bytes, at: variantsOffset)) / upem
        let vCovRel = Int(MathFontMetrics.readUInt16(bytes, at: variantsOffset + 2))
        let vCount = Int(MathFontMetrics.readUInt16(bytes, at: variantsOffset + 6))
        guard vCovRel > 0, variantsOffset + 10 + vCount * 2 <= bytes.count else { return (minOv, [:]) }
        let glyphs = readCoverage(bytes, at: variantsOffset + vCovRel)
        let n = min(vCount, glyphs.count)
        var map: [UInt16: GlyphConstruction] = [:]
        map.reserveCapacity(n)
        for i in 0 ..< n {
            let cRel = Int(MathFontMetrics.readUInt16(bytes, at: variantsOffset + 10 + i * 2))
            let cOff = variantsOffset + cRel
            if let construction = parseGlyphConstruction(bytes, at: cOff, upem: upem) {
                map[glyphs[i]] = construction
            }
        }
        return (minOv, map)
    }

    private static func parseGlyphConstruction(
        _ bytes: [UInt8],
        at offset: Int,
        upem: Double
    ) -> GlyphConstruction? {
        guard offset >= 0, offset + 4 <= bytes.count else { return nil }
        let asmRel = Int(MathFontMetrics.readUInt16(bytes, at: offset))
        let varCount = Int(MathFontMetrics.readUInt16(bytes, at: offset + 2))
        guard offset + 4 + varCount * 4 <= bytes.count else { return nil }
        var variants: [SizeVariant] = []
        variants.reserveCapacity(varCount)
        for i in 0 ..< varCount {
            let gid = MathFontMetrics.readUInt16(bytes, at: offset + 4 + i * 4)
            let adv = Double(MathFontMetrics.readUInt16(bytes, at: offset + 6 + i * 4)) / upem
            variants.append(SizeVariant(glyphID: gid, advanceEm: adv))
        }
        var asmItalic = 0.0
        var parts: [AssemblyPart] = []
        if asmRel > 0 {
            let aOff = offset + asmRel
            if aOff + 6 <= bytes.count {
                asmItalic = Double(MathFontMetrics.readInt16(bytes, at: aOff)) / upem
                let pCount = Int(MathFontMetrics.readUInt16(bytes, at: aOff + 4))
                if aOff + 6 + pCount * 10 <= bytes.count {
                    parts.reserveCapacity(pCount)
                    for k in 0 ..< pCount {
                        let base = aOff + 6 + k * 10
                        let gid = MathFontMetrics.readUInt16(bytes, at: base)
                        let sc = Double(MathFontMetrics.readUInt16(bytes, at: base + 2)) / upem
                        let ec = Double(MathFontMetrics.readUInt16(bytes, at: base + 4)) / upem
                        let fa = Double(MathFontMetrics.readUInt16(bytes, at: base + 6)) / upem
                        let flags = MathFontMetrics.readUInt16(bytes, at: base + 8)
                        parts.append(
                            AssemblyPart(
                                glyphID: gid,
                                startConnectorEm: sc,
                                endConnectorEm: ec,
                                fullAdvanceEm: fa,
                                isExtender: (flags & 0x0001) != 0
                            )
                        )
                    }
                }
            }
        }
        return GlyphConstruction(variants: variants, assemblyItalicCorrectionEm: asmItalic, assemblyParts: parts)
    }

    private static func readCoverage(_ bytes: [UInt8], at offset: Int) -> [UInt16] {
        guard offset >= 0, offset + 4 <= bytes.count else { return [] }
        let format = MathFontMetrics.readUInt16(bytes, at: offset)
        let count = Int(MathFontMetrics.readUInt16(bytes, at: offset + 2))
        if format == 1 {
            guard offset + 4 + count * 2 <= bytes.count else { return [] }
            return (0 ..< count).map { MathFontMetrics.readUInt16(bytes, at: offset + 4 + $0 * 2) }
        }
        if format == 2 {
            guard offset + 4 + count * 6 <= bytes.count else { return [] }
            var out: [UInt16] = []
            for i in 0 ..< count {
                let start = MathFontMetrics.readUInt16(bytes, at: offset + 4 + i * 6)
                let end = MathFontMetrics.readUInt16(bytes, at: offset + 6 + i * 6)
                if start <= end {
                    for g in start ... end { out.append(g) }
                }
            }
            return out
        }
        return []
    }
}
