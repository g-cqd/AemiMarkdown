/// Emits W3C MathML Core (`<math>`) from a ``MathExpression`` AST.
///
/// Supported natively with zero JavaScript, zero CSS hacks, and zero external web fonts across
/// Safari/WebKit (16+), Chrome/Chromium (109+), Firefox, and macOS Quick Look.
/// Every leaf text node is XML-entity escaped; only allowlisted MathML Core tags are emitted (XSS-safe).
public enum MathMLRenderer {
    public static func render(_ expression: MathExpression) -> String {
        var out = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\""
        out += expression.display ? "block" : "inline"
        out += "\">"
        emit(expression.root, variant: .normal, display: expression.display, into: &out)
        out += "</math>"
        return out
    }

    /// Convenience: parses TeX and emits MathML Core, or `nil` if input exceeds ``MathLimits``.
    public static func render(
        _ source: String,
        display: Bool = false,
        limits: MathLimits = .default
    ) -> String? {
        guard let expr = MathParser.parse(source, display: display, limits: limits) else { return nil }
        return render(expr)
    }

    private static func emit(_ node: MathNode, variant: MathStyleVariant, display: Bool, into out: inout String) {
        switch node {
            case .atom(let kind, let text, let atomVariant):
                emitAtom(kind: kind, text: text, variant: atomVariant != .normal ? atomVariant : variant, into: &out)
            case .text(let s):
                out += "<mtext>"
                appendEscaped(s, into: &out)
                out += "</mtext>"
            case .space(let kind):
                out += "<mspace width=\"\(formatEm(kind.emWidth))em\"/>"
            case .row(let children):
                out += "<mrow>"
                for child in children { emit(child, variant: variant, display: display, into: &out) }
                out += "</mrow>"
            case .fraction(let num, let den, let hasRule):
                out += hasRule ? "<mfrac>" : "<mfrac linethickness=\"0\">"
                emit(num, variant: variant, display: false, into: &out)
                emit(den, variant: variant, display: false, into: &out)
                out += "</mfrac>"
            case .root(let index, let radicand):
                emitRoot(index: index, radicand: radicand, variant: variant, display: display, into: &out)
            case .scripts(let base, let sub, let sup, let limits):
                emitScripts(
                    base: base,
                    sub: sub,
                    sup: sup,
                    limits: limits,
                    ctx: EmitContext(variant: variant, display: display),
                    into: &out
                )
            case .accent(let kind, let base):
                emitAccent(kind: kind, base: base, variant: variant, display: display, into: &out)
            case .delimited(let open, let close, let body):
                emitDelimited(open: open, close: close, body: body, variant: variant, display: display, into: &out)
            case .matrix(let kind, let rows):
                emitMatrix(kind: kind, rows: rows, variant: variant, display: display, into: &out)
            case .styled(let innerVariant, let body):
                emit(body, variant: innerVariant, display: display, into: &out)
            case .displayStyle(let innerDisplay, let body):
                out += "<mstyle displaystyle=\"\(innerDisplay ? "true" : "false")\">"
                emit(body, variant: variant, display: innerDisplay, into: &out)
                out += "</mstyle>"
        }
    }

    private static func emitAtom(kind: MathAtomKind, text: String, variant: MathStyleVariant, into out: inout String) {
        let styled = MathSymbols.styledText(text, variant: variant)
        switch kind {
            case .number:
                out += "<mn>"
                appendEscaped(styled, into: &out)
                out += "</mn>"
            case .identifier:
                out += variant == .roman ? "<mi mathvariant=\"normal\">" : "<mi>"
                appendEscaped(styled, into: &out)
                out += "</mi>"
            case .operatorName, .ordinary:
                out += "<mi mathvariant=\"normal\">"
                appendEscaped(styled, into: &out)
                out += "</mi>"
            case .open, .close:
                out += "<mo stretchy=\"false\">"
                appendEscaped(styled, into: &out)
                out += "</mo>"
            case .bigOperator, .binary, .relation, .punctuation:
                out += "<mo>"
                appendEscaped(styled, into: &out)
                out += "</mo>"
            case .space:
                out += "<mspace width=\"0.25em\"/>"
        }
    }

    private static func emitRoot(
        index: MathNode?,
        radicand: MathNode,
        variant: MathStyleVariant,
        display: Bool,
        into out: inout String
    ) {
        if let index {
            out += "<mroot>"
            emit(radicand, variant: variant, display: display, into: &out)
            emit(index, variant: variant, display: false, into: &out)
            out += "</mroot>"
        } else {
            out += "<msqrt>"
            emit(radicand, variant: variant, display: display, into: &out)
            out += "</msqrt>"
        }
    }

    private struct EmitContext {
        let variant: MathStyleVariant
        let display: Bool
    }

    private static func emitScripts(
        base: MathNode,
        sub: MathNode?,
        sup: MathNode?,
        limits: Bool,
        ctx: EmitContext,
        into out: inout String
    ) {
        let stacked = limits && ctx.display
        switch (sub, sup) {
            case (let s?, let p?):
                out += stacked ? "<munderover>" : "<msubsup>"
                emit(base, variant: ctx.variant, display: ctx.display, into: &out)
                emit(s, variant: ctx.variant, display: false, into: &out)
                emit(p, variant: ctx.variant, display: false, into: &out)
                out += stacked ? "</munderover>" : "</msubsup>"
            case (let s?, nil):
                out += stacked ? "<munder>" : "<msub>"
                emit(base, variant: ctx.variant, display: ctx.display, into: &out)
                emit(s, variant: ctx.variant, display: false, into: &out)
                out += stacked ? "</munder>" : "</msub>"
            case (nil, let p?):
                out += stacked ? "<mover>" : "<msup>"
                emit(base, variant: ctx.variant, display: ctx.display, into: &out)
                emit(p, variant: ctx.variant, display: false, into: &out)
                out += stacked ? "</mover>" : "</msup>"
            case (nil, nil):
                emit(base, variant: ctx.variant, display: ctx.display, into: &out)
        }
    }

    private static func emitAccent(
        kind: MathAccentKind,
        base: MathNode,
        variant: MathStyleVariant,
        display: Bool,
        into out: inout String
    ) {
        let (isUnder, glyph, stretchy) = accentGlyph(kind)
        out += isUnder ? "<munder>" : "<mover accent=\"true\">"
        emit(base, variant: variant, display: display, into: &out)
        out += stretchy ? "<mo stretchy=\"true\">" : "<mo>"
        appendEscaped(glyph, into: &out)
        out += "</mo>"
        out += isUnder ? "</munder>" : "</mover>"
    }

    private static func emitDelimited(
        open: String,
        close: String,
        body: MathNode,
        variant: MathStyleVariant,
        display: Bool,
        into out: inout String
    ) {
        out += "<mrow>"
        if !open.isEmpty {
            out += "<mo fence=\"true\" stretchy=\"true\">"
            appendEscaped(open, into: &out)
            out += "</mo>"
        }
        emit(body, variant: variant, display: display, into: &out)
        if !close.isEmpty {
            out += "<mo fence=\"true\" stretchy=\"true\">"
            appendEscaped(close, into: &out)
            out += "</mo>"
        }
        out += "</mrow>"
    }

    private static func emitMatrix(
        kind: MathMatrixKind,
        rows: [[MathNode]],
        variant: MathStyleVariant,
        display: Bool,
        into out: inout String
    ) {
        let (open, close) = kind.delimiters
        out += "<mrow>"
        if !open.isEmpty {
            out += "<mo fence=\"true\" stretchy=\"true\">"
            appendEscaped(open, into: &out)
            out += "</mo>"
        }
        out += "<mtable>"
        for row in rows {
            out += "<mtr>"
            for cell in row {
                out += "<mtd>"
                emit(cell, variant: variant, display: display, into: &out)
                out += "</mtd>"
            }
            out += "</mtr>"
        }
        out += "</mtable>"
        if !close.isEmpty {
            out += "<mo fence=\"true\" stretchy=\"true\">"
            appendEscaped(close, into: &out)
            out += "</mo>"
        }
        out += "</mrow>"
    }

    private static func accentGlyph(_ kind: MathAccentKind) -> (isUnder: Bool, glyph: String, stretchy: Bool) {
        switch kind {
            case .hat: (false, "^", false)
            case .wideHat: (false, "^", true)
            case .tilde: (false, "~", false)
            case .wideTilde: (false, "~", true)
            case .bar: (false, "\u{00AF}", false)
            case .overline: (false, "\u{00AF}", true)
            case .underline: (true, "_", true)
            case .vec: (false, "\u{2192}", false)
            case .dot: (false, "\u{02D9}", false)
            case .ddot: (false, "\u{00A8}", false)
            case .acute: (false, "\u{00B4}", false)
            case .grave: (false, "`", false)
            case .breve: (false, "\u{02D8}", false)
            case .check: (false, "\u{02C7}", false)
            case .overbrace: (false, "\u{23DE}", true)
            case .underbrace: (true, "\u{23DF}", true)
        }
    }

    private static func formatEm(_ value: Double) -> String {
        let hundredths = Int((value * 100.0).rounded())
        let sign = hundredths < 0 ? "-" : ""
        let absVal = abs(hundredths)
        let whole = absVal / 100
        let frac = absVal % 100
        if frac == 0 { return "\(sign)\(whole)" }
        let fracStr = frac < 10 ? "0\(frac)" : "\(frac)"
        return "\(sign)\(whole).\(fracStr)"
    }

    private static func appendEscaped(_ text: String, into out: inout String) {
        for scalar in text.unicodeScalars {
            switch scalar {
                case "&": out += "&amp;"
                case "<": out += "&lt;"
                case ">": out += "&gt;"
                case "\"": out += "&quot;"
                default: out.unicodeScalars.append(scalar)
            }
        }
    }
}
