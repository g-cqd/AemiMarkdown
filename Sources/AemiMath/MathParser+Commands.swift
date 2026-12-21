/// Command and environment parsing for ``MathParser``.
extension MathParser {
    mutating func parseCommand(_ name: String) -> MathNode? {
        if let structural = parseStructuralCommand(name) { return structural }
        if let styled = parseStyleOrAccentCommand(name) { return styled }
        if let spacing = parseSpacingOrSpecialCommand(name) { return spacing }
        if exceeded { return nil }
        if let entry = MathSymbols.commands[name] {
            return .atom(kind: entry.kind, text: entry.text)
        }
        return .atom(kind: .ordinary, text: "\\" + name)
    }

    private mutating func parseStructuralCommand(_ name: String) -> MathNode? {
        switch name {
            case "def", "edef", "gdef", "xdef", "let", "newcommand", "renewcommand",
                "expandafter", "loop", "input", "include", "write":
                exceeded = true
                return nil
            case "frac", "dfrac", "tfrac", "cfrac":
                return parseFraction(hasRule: true, wrapParens: false)
            case "binom", "dbinom", "tbinom":
                return parseFraction(hasRule: false, wrapParens: true)
            case "sqrt":
                return parseSqrt()
            case "left":
                return parseLeftRight()
            case "right":
                return .row([])
            case "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr", "Biggl", "Biggr":
                let d = readDelimiter()
                return d.isEmpty ? .row([]) : .atom(kind: .ordinary, text: d)
            case "begin":
                return parseEnvironment()
            case "end":
                _ = parseRawBracedText()
                return .row([])
            case "text", "textrm", "textbf", "textit", "mbox", "hbox":
                return .text(parseRawBracedText())
            case "operatorname":
                return .atom(kind: .operatorName, text: parseRawBracedText())
            default:
                return nil
        }
    }

    private mutating func parseStyleOrAccentCommand(_ name: String) -> MathNode? {
        switch name {
            case "mathrm", "rm": parseStyled(.roman)
            case "mathit", "it": parseStyled(.italic)
            case "mathbf", "bf", "boldsymbol", "bm": parseStyled(.bold)
            case "mathbb": parseStyled(.blackboard)
            case "mathcal": parseStyled(.calligraphic)
            case "mathfrak": parseStyled(.fraktur)
            case "mathsf": parseStyled(.sansSerif)
            case "mathtt": parseStyled(.monospace)
            case "hat": parseAccent(.hat)
            case "widehat": parseAccent(.wideHat)
            case "tilde": parseAccent(.tilde)
            case "widetilde": parseAccent(.wideTilde)
            case "bar": parseAccent(.bar)
            case "overline": parseAccent(.overline)
            case "underline": parseAccent(.underline)
            case "vec": parseAccent(.vec)
            case "dot": parseAccent(.dot)
            case "ddot": parseAccent(.ddot)
            case "acute": parseAccent(.acute)
            case "grave": parseAccent(.grave)
            case "breve": parseAccent(.breve)
            case "check": parseAccent(.check)
            case "overbrace": parseAccent(.overbrace)
            case "underbrace": parseAccent(.underbrace)
            default: nil
        }
    }

    private mutating func parseSpacingOrSpecialCommand(_ name: String) -> MathNode? {
        switch name {
            case "!": return .space(.negativeThin)
            case ",", "thinspace": return .space(.thin)
            case ":", ">", "medspace": return .space(.medium)
            case ";", "thickspace": return .space(.thick)
            case "quad": return .space(.quad)
            case "qquad": return .space(.qquad)
            case "displaystyle":
                return .displayStyle(display: true, body: parseSequence(stopAt: .closeBrace))
            case "textstyle", "scriptstyle", "scriptscriptstyle":
                return .displayStyle(display: false, body: parseSequence(stopAt: .closeBrace))
            case "not":
                if let next = parsePrimary(), case .atom(let k, let t, let v) = next {
                    if t == "=" { return .atom(kind: .relation, text: "\u{2260}", variant: v) }
                    if t == "\u{2208}" { return .atom(kind: .relation, text: "\u{2209}", variant: v) }
                    if t == "\u{2261}" { return .atom(kind: .relation, text: "\u{2262}", variant: v) }
                    return .atom(kind: k, text: t + "\u{0338}", variant: v)
                }
                return .atom(kind: .relation, text: "\u{0338}")
            case "color":
                _ = parseRawBracedText()
                return .row([])
            case "textcolor":
                _ = parseRawBracedText()
                return parseGroupOrAtom()
            case "boxed":
                return parseGroupOrAtom()
            default:
                return nil
        }
    }

    private mutating func parseFraction(hasRule: Bool, wrapParens: Bool) -> MathNode? {
        guard enterNesting() else { return nil }
        defer { exitNesting() }
        let num = parseGroupOrAtom()
        let den = parseGroupOrAtom()
        let frac = MathNode.fraction(numerator: num, denominator: den, hasRule: hasRule)
        return wrapParens ? .delimited(open: "(", close: ")", body: frac) : frac
    }

    private mutating func parseSqrt() -> MathNode? {
        guard enterNesting() else { return nil }
        defer { exitNesting() }
        var idx: MathNode?
        if cursor < tokens.count, tokens[cursor] == .text("[") {
            cursor += 1
            idx = parseSequence(stopAt: .bracket)
            if cursor < tokens.count, tokens[cursor] == .text("]") { cursor += 1 }
        }
        return .root(index: idx, radicand: parseGroupOrAtom())
    }

    private mutating func parseLeftRight() -> MathNode? {
        guard enterNesting() else { return nil }
        defer { exitNesting() }
        let openDel = readDelimiter()
        let body = parseSequence(stopAt: .rightDelimiter)
        var closeDel = ""
        if cursor < tokens.count, tokens[cursor] == .command("right") {
            cursor += 1
            closeDel = readDelimiter()
        }
        return .delimited(open: openDel, close: closeDel, body: body)
    }

    private mutating func parseStyled(_ variant: MathStyleVariant) -> MathNode? {
        guard enterNesting() else { return nil }
        defer { exitNesting() }
        return .styled(variant: variant, body: parseGroupOrAtom())
    }

    private mutating func parseAccent(_ kind: MathAccentKind) -> MathNode? {
        guard enterNesting() else { return nil }
        defer { exitNesting() }
        return .accent(kind: kind, base: parseGroupOrAtom())
    }

    private mutating func readDelimiter() -> String {
        guard cursor < tokens.count else { return "" }
        switch tokens[cursor] {
            case .text("."):
                cursor += 1
                return ""
            case .text(let s):
                cursor += 1
                return s
            case .command(let cmd):
                cursor += 1
                if let entry = MathSymbols.commands[cmd] { return entry.text }
                return cmd == "." ? "" : cmd
            default:
                return ""
        }
    }

    private mutating func parseEnvironment() -> MathNode? {
        guard enterNesting() else { return nil }
        defer { exitNesting() }
        let rawEnv = parseRawBracedText()
        let envName = String(rawEnv.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        if envName == "array" && cursor < tokens.count && tokens[cursor] == .openBrace {
            _ = parseRawBracedText()
        }
        let kind: MathMatrixKind =
            switch envName {
                case "pmatrix": .paren
                case "bmatrix": .bracket
                case "Bmatrix": .brace
                case "vmatrix": .pipe
                case "Vmatrix": .doublePipe
                case "cases", "dcases", "rcases": .cases
                case "aligned", "align", "align*", "gathered", "gather", "gather*", "split", "eqnarray": .aligned
                default: .plain
            }
        var rows: [[MathNode]] = []
        var currentRow: [MathNode] = []
        var cellCount = 0
        while cursor < tokens.count, !exceeded {
            if tokens[cursor] == .command("end") {
                cursor += 1
                _ = parseRawBracedText()
                break
            }
            let cell = parseSequence(stopAt: .endEnvironment)
            cellCount += 1
            if cellCount > limits.maxMatrixCells {
                exceeded = true
                return nil
            }
            currentRow.append(cell)
            if cursor < tokens.count {
                switch tokens[cursor] {
                    case .alignment: cursor += 1
                    case .lineBreak:
                        cursor += 1
                        rows.append(currentRow)
                        currentRow = []
                    case .command("end"): continue
                    default: cursor += 1
                }
            }
        }
        if !currentRow.isEmpty { rows.append(currentRow) }
        return .matrix(kind: kind, rows: rows)
    }
}
