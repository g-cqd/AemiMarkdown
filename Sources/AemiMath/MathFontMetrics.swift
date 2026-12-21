/// OpenType `MATH` table metrics (ISO/IEC 14496-22 §OpenType MATH table) parsed directly from
/// font bytes (e.g. macOS system `/System/Library/Fonts/Supplemental/STIXTwoMath.otf`), with
/// TeX Computer Modern / STIX Two defaults when running on platforms without a `MATH` table.
public struct MathFontMetrics: Sendable, Equatable {
    public var unitsPerEm: Double
    public var scriptPercentScaleDown: Double
    public var scriptScriptPercentScaleDown: Double
    public var axisHeight: Double
    public var fractionNumeratorShiftUp: Double
    public var fractionNumeratorDisplayStyleShiftUp: Double
    public var fractionDenominatorShiftDown: Double
    public var fractionDenominatorDisplayStyleShiftDown: Double
    public var fractionNumeratorGapMin: Double
    public var fractionDenominatorGapMin: Double
    public var fractionRuleThickness: Double
    public var radicalRuleThickness: Double
    public var radicalVerticalGap: Double
    public var radicalDisplayStyleVerticalGap: Double
    public var superscriptShiftUp: Double
    public var subscriptShiftDown: Double
    public var upperLimitGapMin: Double
    public var lowerLimitGapMin: Double

    /// STIX Two Math / TeX defaults (normalized in em units).
    public static let stixTwoDefaults = MathFontMetrics(
        unitsPerEm: 1000,
        scriptPercentScaleDown: 0.70,
        scriptScriptPercentScaleDown: 0.55,
        axisHeight: 0.258,
        fractionNumeratorShiftUp: 0.48,
        fractionNumeratorDisplayStyleShiftUp: 0.64,
        fractionDenominatorShiftDown: 0.44,
        fractionDenominatorDisplayStyleShiftDown: 0.62,
        fractionNumeratorGapMin: 0.12,
        fractionDenominatorGapMin: 0.12,
        fractionRuleThickness: 0.068,
        radicalRuleThickness: 0.068,
        radicalVerticalGap: 0.11,
        radicalDisplayStyleVerticalGap: 0.15,
        superscriptShiftUp: 0.36,
        subscriptShiftDown: 0.21,
        upperLimitGapMin: 0.14,
        lowerLimitGapMin: 0.16
    )

    /// Parses OpenType `MathConstants` directly from a raw `MATH` table buffer (big-endian) and `unitsPerEm`.
    /// Returns `nil` if the buffer is truncated or has an unsupported version.
    public static func parseOpenTypeMathTable(_ bytes: [UInt8], unitsPerEm: Int) -> MathFontMetrics? {
        guard unitsPerEm > 0, bytes.count >= 10 else { return nil }
        let major = readUInt16(bytes, at: 0)
        let minor = readUInt16(bytes, at: 2)
        guard major == 1, minor == 0 else { return nil }
        let constantsOffset = Int(readUInt16(bytes, at: 4))
        // MathConstants header up through radicalDegreeBottomRaisePercent needs >= 212 bytes.
        guard constantsOffset >= 10, constantsOffset + 190 <= bytes.count else { return nil }
        let upem = Double(unitsPerEm)

        func s16(_ rel: Int) -> Double { Double(readInt16(bytes, at: constantsOffset + rel)) }
        // MathValueRecord = Int16 value + UInt16 deviceTableOffset (4 bytes each).
        func rec(_ rel: Int) -> Double { Double(readInt16(bytes, at: constantsOffset + rel)) / upem }

        let scriptScale = max(0.45, min(0.85, s16(0) / 100.0))
        let scriptScriptScale = max(0.35, min(0.75, s16(2) / 100.0))
        // Offsets inside OpenType MathConstants table (spec table):
        //   0: scriptPercentScaleDown (int16)
        //   2: scriptScriptPercentScaleDown (int16)
        //   4: delimitedSubFormulaMinHeight (uint16)
        //   6: displayOperatorMinHeight (uint16)
        //   8: mathLeading (MathValueRecord, 4B)
        //  12: axisHeight (4B)
        //  16: accentBaseHeight (4B)
        //  20: flattenedAccentBaseHeight (4B)
        //  24: subscriptShiftDown (4B)
        //  28: subscriptTopMax (4B)
        //  32: subscriptBaselineDropMin (4B)
        //  36: superscriptShiftUp (4B)
        //  40..84: super/sub gaps & stack shifts
        //  88: fractionNumeratorShiftUp (4B)
        //  92: fractionNumeratorDisplayStyleShiftUp (4B)
        //  96: fractionDenominatorShiftDown (4B)
        // 100: fractionDenominatorDisplayStyleShiftDown (4B)
        // 104: fractionNumeratorGapMin (4B)
        // 108: fractionNumDisplayStyleGapMin (4B)
        // 112: fractionRuleThickness (4B)
        // 116: fractionDenominatorGapMin (4B)
        // 120: fractionDenomDisplayStyleGapMin (4B)
        // 144: upperLimitGapMin (4B)
        // 152: lowerLimitGapMin (4B)
        // 164: radicalVerticalGap (4B)
        // 168: radicalDisplayStyleVerticalGap (4B)
        // 172: radicalRuleThickness (4B)
        return MathFontMetrics(
            unitsPerEm: upem,
            scriptPercentScaleDown: scriptScale,
            scriptScriptPercentScaleDown: scriptScriptScale,
            axisHeight: max(0.15, rec(12)),
            fractionNumeratorShiftUp: max(0.30, rec(88)),
            fractionNumeratorDisplayStyleShiftUp: max(0.45, rec(92)),
            fractionDenominatorShiftDown: max(0.30, rec(96)),
            fractionDenominatorDisplayStyleShiftDown: max(0.45, rec(100)),
            fractionNumeratorGapMin: max(0.06, rec(104)),
            fractionDenominatorGapMin: max(0.06, rec(116)),
            fractionRuleThickness: max(0.04, rec(112)),
            radicalRuleThickness: max(0.04, rec(172)),
            radicalVerticalGap: max(0.06, rec(164)),
            radicalDisplayStyleVerticalGap: max(0.08, rec(168)),
            superscriptShiftUp: max(0.25, rec(36)),
            subscriptShiftDown: max(0.12, rec(24)),
            upperLimitGapMin: max(0.08, rec(144)),
            lowerLimitGapMin: max(0.08, rec(152))
        )
    }

    private static func readUInt16(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
    }

    private static func readInt16(_ bytes: [UInt8], at offset: Int) -> Int16 {
        Int16(bitPattern: readUInt16(bytes, at: offset))
    }
}
