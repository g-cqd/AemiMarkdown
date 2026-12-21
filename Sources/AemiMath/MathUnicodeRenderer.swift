/// Renders a ``MathExpression`` to crisp Unicode math text (single-line for inline math, and 2D Unicode
/// box art with horizontal fraction bars, stacked limits, and multi-line matrices for display math).
///
/// Designed for `TerminalKit`, `Ask`, and lightweight inline text fallbacks with zero dependencies.
public enum MathUnicodeRenderer {
    /// Single-line Unicode rendering (ideal for inline `$…$` inside terminal paragraphs and table cells).
    public static func renderInline(_ expression: MathExpression) -> String {
        var out = ""
        emitInline(expression.root, variant: .normal, into: &out)
        return out
    }

    /// Convenience: parses TeX and returns single-line Unicode math, or `nil` if input exceeds limits.
    public static func renderInline(_ source: String, limits: MathLimits = .default) -> String? {
        guard let expr = MathParser.parse(source, display: false, limits: limits) else { return nil }
        return renderInline(expr)
    }

    /// Multi-line 2D Unicode box-art rendering for display equations (`$$…$$`, ```` ```math ````).
    public static func renderDisplayLines(_ expression: MathExpression) -> [String] {
        layoutBox(expression.root, variant: .normal).lines
    }

    public static func renderDisplayLines(_ source: String, limits: MathLimits = .default) -> [String]? {
        guard let expr = MathParser.parse(source, display: true, limits: limits) else { return nil }
        return renderDisplayLines(expr)
    }

    static func emitInline(_ node: MathNode, variant: MathStyleVariant, into out: inout String) {
        switch node {
            case .atom(let kind, let text, let atomVariant):
                emitInlineAtom(
                    kind: kind,
                    text: text,
                    variant: atomVariant != .normal ? atomVariant : variant,
                    into: &out
                )
            case .text(let s): out.append(s)
            case .space(let kind): emitSpace(kind, into: &out)
            case .row(let children):
                var prevKind: MathAtomKind?
                for child in children {
                    if case .atom(let k, let t, let v) = child, k == .binary,
                        prevKind == nil || prevKind == .open || prevKind == .relation || prevKind == .binary
                            || prevKind == .punctuation || prevKind == .bigOperator
                    {
                        out.append(MathSymbols.styledText(t, variant: v != .normal ? v : variant))
                    } else {
                        emitInline(child, variant: variant, into: &out)
                    }
                    if case .atom(let k, _, _) = child { prevKind = k } else { prevKind = .ordinary }
                }
            case .fraction(let num, let den, let hasRule):
                emitInlineFraction(num: num, den: den, hasRule: hasRule, variant: variant, into: &out)
            case .root(let index, let radicand):
                emitInlineRoot(index: index, radicand: radicand, variant: variant, into: &out)
            case .scripts(let base, let sub, let sup, _):
                emitInlineScripts(base: base, sub: sub, sup: sup, variant: variant, into: &out)
            case .accent(let kind, let base):
                emitInlineAccent(kind: kind, base: base, variant: variant, into: &out)
            case .delimited(let open, let close, let body):
                out.append(open)
                emitInline(body, variant: variant, into: &out)
                out.append(close)
            case .matrix(let kind, let rows):
                emitInlineMatrix(kind: kind, rows: rows, variant: variant, into: &out)
            case .styled(let innerVariant, let body):
                emitInline(body, variant: innerVariant, into: &out)
            case .displayStyle(_, let body):
                emitInline(body, variant: variant, into: &out)
        }
    }

    private static func emitInlineAtom(
        kind: MathAtomKind,
        text: String,
        variant: MathStyleVariant,
        into out: inout String
    ) {
        let styled = MathSymbols.styledText(text, variant: variant)
        switch kind {
            case .binary, .relation:
                if !out.isEmpty, !out.hasSuffix(" "), !out.hasSuffix("("), !out.hasSuffix("[") { out.append(" ") }
                out.append(styled)
                out.append(" ")
            case .punctuation:
                out.append(styled)
                out.append(" ")
            case .operatorName:
                if !out.isEmpty, !out.hasSuffix(" "), !out.hasSuffix("(") { out.append(" ") }
                out.append(styled)
            default:
                out.append(styled)
        }
    }

    private static func emitSpace(_ kind: MathSpaceKind, into out: inout String) {
        switch kind {
            case .negativeThin: break
            case .thin, .medium, .thick: out.append(" ")
            case .quad: out.append("  ")
            case .qquad: out.append("    ")
        }
    }

    private static func emitInlineFraction(
        num: MathNode,
        den: MathNode,
        hasRule: Bool,
        variant: MathStyleVariant,
        into out: inout String
    ) {
        var n = ""
        var d = ""
        emitInline(num, variant: variant, into: &n)
        emitInline(den, variant: variant, into: &d)
        n = n.trimmingSpaces()
        d = d.trimmingSpaces()
        if !hasRule {
            out.append("C(\(n), \(d))")
        } else {
            let nWrap = needsParensInFraction(num) ? "(\(n))" : n
            let dWrap = needsParensInFraction(den) ? "(\(d))" : d
            out.append("\(nWrap)/\(dWrap)")
        }
    }

    private static func emitInlineRoot(
        index: MathNode?,
        radicand: MathNode,
        variant: MathStyleVariant,
        into out: inout String
    ) {
        if let index {
            var idxStr = ""
            emitInline(index, variant: variant, into: &idxStr)
            let trimmed = idxStr.trimmingSpaces()
            out.append(toSuperscript(trimmed) ?? trimmed)
        }
        var body = ""
        emitInline(radicand, variant: variant, into: &body)
        body = body.trimmingSpaces()
        out.append(body.count <= 1 ? "\u{221A}\(body)" : "\u{221A}(\(body))")
    }

    private static func emitInlineScripts(
        base: MathNode,
        sub: MathNode?,
        sup: MathNode?,
        variant: MathStyleVariant,
        into out: inout String
    ) {
        emitInline(base, variant: variant, into: &out)
        if let sub {
            var s = ""
            emitInline(sub, variant: variant, into: &s)
            s = s.trimmingSpaces()
            out.append(toSubscript(s) ?? "_(\(s))")
        }
        if let sup {
            var s = ""
            emitInline(sup, variant: variant, into: &s)
            s = s.trimmingSpaces()
            out.append(toSuperscript(s) ?? "^(\(s))")
        }
    }

    private static func emitInlineAccent(
        kind: MathAccentKind,
        base: MathNode,
        variant: MathStyleVariant,
        into out: inout String
    ) {
        var b = ""
        emitInline(base, variant: variant, into: &b)
        b = b.trimmingSpaces()
        out.append(b)
        if let combining = combiningMark(for: kind), b.count == 1 {
            out.unicodeScalars.append(combining)
        }
    }

    private static func emitInlineMatrix(
        kind: MathMatrixKind,
        rows: [[MathNode]],
        variant: MathStyleVariant,
        into out: inout String
    ) {
        let (open, close) = kind.delimiters
        out.append(open.isEmpty ? "[" : open)
        for (rIdx, row) in rows.enumerated() {
            if rIdx > 0 { out.append("; ") }
            for (cIdx, cell) in row.enumerated() {
                if cIdx > 0 { out.append(", ") }
                var cellStr = ""
                emitInline(cell, variant: variant, into: &cellStr)
                out.append(cellStr.trimmingSpaces())
            }
        }
        out.append(close.isEmpty ? "]" : close)
    }

    private static func needsParensInFraction(_ node: MathNode) -> Bool {
        if case .row(let items) = node { return items.count > 1 }
        return false
    }

    private static func combiningMark(for kind: MathAccentKind) -> UnicodeScalar? {
        switch kind {
            case .hat, .wideHat: UnicodeScalar(0x0302)
            case .tilde, .wideTilde: UnicodeScalar(0x0303)
            case .bar, .overline: UnicodeScalar(0x0304)
            case .underline: UnicodeScalar(0x0332)
            case .vec: UnicodeScalar(0x20D7)
            case .dot: UnicodeScalar(0x0307)
            case .ddot: UnicodeScalar(0x0308)
            case .acute: UnicodeScalar(0x0301)
            case .grave: UnicodeScalar(0x0300)
            case .breve: UnicodeScalar(0x0306)
            case .check: UnicodeScalar(0x030C)
            case .overbrace, .underbrace: nil
        }
    }
}

extension String {
    func trimmingSpaces() -> String {
        var s = self[...]
        while let first = s.first, first == " " { s = s.dropFirst() }
        while let last = s.last, last == " " { s = s.dropLast() }
        return String(s)
    }
}
