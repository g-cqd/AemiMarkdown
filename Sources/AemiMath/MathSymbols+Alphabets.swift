/// Unicode Mathematical Alphanumeric Symbol transforms for `\mathbb`, `\mathcal`, `\mathfrak`,
/// `\mathbf`, `\mathit`, `\mathsf`, and `\mathtt`.
extension MathSymbols {
    /// Transforms an ASCII character into its Unicode Mathematical Alphanumeric Symbol for the given variant.
    public static func styledCharacter(_ scalar: UnicodeScalar, variant: MathStyleVariant) -> UnicodeScalar {
        let v = scalar.value
        switch variant {
            case .blackboard: return blackboard(v, fallback: scalar)
            case .calligraphic: return calligraphic(v, fallback: scalar)
            case .fraktur: return fraktur(v, fallback: scalar)
            case .bold: return shiftASCII(v, upper: 0x1D400, lower: 0x1D41A, digit: 0x1D7CE, fallback: scalar)
            case .italic:
                if v == 0x68 { return UnicodeScalar(0x210E)! }
                if let greek = italicGreek(v) { return greek }
                return shiftASCII(v, upper: 0x1D434, lower: 0x1D44E, digit: nil, fallback: scalar)
            case .boldItalic: return shiftASCII(v, upper: 0x1D468, lower: 0x1D482, digit: nil, fallback: scalar)
            case .sansSerif: return shiftASCII(v, upper: 0x1D5A0, lower: 0x1D5BA, digit: 0x1D7E2, fallback: scalar)
            case .monospace: return shiftASCII(v, upper: 0x1D670, lower: 0x1D68A, digit: 0x1D7F6, fallback: scalar)
            case .normal, .roman: return scalar
        }
    }

    public static func styledText(_ text: String, variant: MathStyleVariant) -> String {
        guard variant != .normal && variant != .roman else { return text }
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            out.unicodeScalars.append(styledCharacter(scalar, variant: variant))
        }
        return out
    }

    private static func italicGreek(_ v: UInt32) -> UnicodeScalar? {
        // Greek lowercase α (0x03B1) .. ω (0x03C9) -> Mathematical Italic Small α (0x1D6FC) .. ω (0x1D714)
        if (0x03B1 ... 0x03C9).contains(v) {
            return UnicodeScalar(0x1D6FC + (v - 0x03B1))
        }
        switch v {
            case 0x03F5: return UnicodeScalar(0x1D716)  // ϵ -> 𝜖
            case 0x03D1: return UnicodeScalar(0x1D717)  // ϑ -> 𝜗
            case 0x03F0: return UnicodeScalar(0x1D718)  // ϰ -> 𝜘
            case 0x03D5: return UnicodeScalar(0x1D719)  // ϕ -> 𝜙
            case 0x03F1: return UnicodeScalar(0x1D71A)  // ϱ -> 𝜚
            case 0x03D6: return UnicodeScalar(0x1D71B)  // ϖ -> 𝜛
            default: return nil
        }
    }

    private static func shiftASCII(
        _ v: UInt32,
        upper: UInt32,
        lower: UInt32,
        digit: UInt32?,
        fallback: UnicodeScalar
    ) -> UnicodeScalar {
        if (0x41 ... 0x5A).contains(v) { return UnicodeScalar(upper + (v - 0x41)) ?? fallback }
        if (0x61 ... 0x7A).contains(v) { return UnicodeScalar(lower + (v - 0x61)) ?? fallback }
        if let digit, (0x30 ... 0x39).contains(v) { return UnicodeScalar(digit + (v - 0x30)) ?? fallback }
        return fallback
    }

    private static func blackboard(_ v: UInt32, fallback: UnicodeScalar) -> UnicodeScalar {
        switch v {
            case 0x43: UnicodeScalar(0x2102)!
            case 0x48: UnicodeScalar(0x210D)!
            case 0x4E: UnicodeScalar(0x2115)!
            case 0x50: UnicodeScalar(0x2119)!
            case 0x51: UnicodeScalar(0x211A)!
            case 0x52: UnicodeScalar(0x211D)!
            case 0x5A: UnicodeScalar(0x2124)!
            default: shiftASCII(v, upper: 0x1D538, lower: 0x1D552, digit: 0x1D7D8, fallback: fallback)
        }
    }

    private static func calligraphic(_ v: UInt32, fallback: UnicodeScalar) -> UnicodeScalar {
        switch v {
            case 0x42: UnicodeScalar(0x212C)!
            case 0x45: UnicodeScalar(0x2130)!
            case 0x46: UnicodeScalar(0x2131)!
            case 0x48: UnicodeScalar(0x210B)!
            case 0x49: UnicodeScalar(0x2110)!
            case 0x4C: UnicodeScalar(0x2112)!
            case 0x4D: UnicodeScalar(0x2133)!
            case 0x52: UnicodeScalar(0x211B)!
            default: shiftASCII(v, upper: 0x1D49C, lower: 0x1D4B6, digit: nil, fallback: fallback)
        }
    }

    private static func fraktur(_ v: UInt32, fallback: UnicodeScalar) -> UnicodeScalar {
        switch v {
            case 0x43: UnicodeScalar(0x212D)!
            case 0x48: UnicodeScalar(0x210C)!
            case 0x49: UnicodeScalar(0x2111)!
            case 0x52: UnicodeScalar(0x211C)!
            case 0x5A: UnicodeScalar(0x2128)!
            default: shiftASCII(v, upper: 0x1D504, lower: 0x1D51E, digit: nil, fallback: fallback)
        }
    }
}
