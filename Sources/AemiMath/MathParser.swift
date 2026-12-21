/// Zero-dependency, bounded LaTeX math parser producing a ``MathExpression`` AST.
///
/// Enforces ``MathLimits`` (input length, nesting depth, total nodes, matrix cells) via the formally
/// verified ``MathLimits/budgetAdmits(nodes:maxNodes:depth:maxDepth:)`` gate, and refuses macro-expansion
/// primitives (`\def`, `\newcommand`, `\expandafter`, `\loop`, `\input`) so hostile TeX cannot DoS the host.
public struct MathParser: Sendable {
    enum Token: Equatable {
        case command(String)
        case openBrace
        case closeBrace
        case superscript
        case subscriptOp
        case alignment
        case lineBreak
        case text(String)
    }

    enum StopCondition {
        case closeBrace
        case rightDelimiter
        case endEnvironment
        case bracket
    }

    let tokens: [Token]
    let limits: MathLimits
    var cursor = 0
    var nodeCount = 0
    var depth = 0
    var exceeded = false

    public static func parse(
        _ source: String,
        display: Bool = false,
        limits: MathLimits = .default
    ) -> MathExpression? {
        guard source.utf8.count <= limits.maxInputBytes else { return nil }
        let tokens = tokenize(source)
        var parser = MathParser(tokens: tokens, limits: limits)
        let root = parser.parseSequence(stopAt: nil)
        guard !parser.exceeded else { return nil }
        return MathExpression(display: display, root: root, source: source)
    }

    // MARK: - Lexer

    private static func tokenize(_ source: String) -> [Token] {
        var out: [Token] = []
        let scalars = Array(source.unicodeScalars)
        var i = 0
        let n = scalars.count
        while i < n {
            let s = scalars[i]
            switch s {
                case " ", "\t", "\n", "\r": i += 1
                case "%":
                    while i < n, scalars[i] != "\n" { i += 1 }
                case "{":
                    out.append(.openBrace)
                    i += 1
                case "}":
                    out.append(.closeBrace)
                    i += 1
                case "^":
                    out.append(.superscript)
                    i += 1
                case "_":
                    out.append(.subscriptOp)
                    i += 1
                case "&":
                    out.append(.alignment)
                    i += 1
                case "~":
                    out.append(.command(" "))
                    i += 1
                case "\\":
                    lexBackslash(scalars, index: &i, into: &out)
                default:
                    if isASCIIDigit(s) {
                        let start = i
                        while i < n,
                            isASCIIDigit(scalars[i])
                                || (scalars[i] == "." && i + 1 < n && isASCIIDigit(scalars[i + 1]))
                        {
                            i += 1
                        }
                        out.append(.text(String(String.UnicodeScalarView(scalars[start ..< i]))))
                    } else {
                        out.append(.text(String(s)))
                        i += 1
                    }
            }
        }
        return out
    }

    private static func lexBackslash(_ scalars: [UnicodeScalar], index i: inout Int, into out: inout [Token]) {
        let n = scalars.count
        i += 1
        guard i < n else { return }
        let next = scalars[i]
        if next == "\\" {
            out.append(.lineBreak)
            i += 1
            if i < n, scalars[i] == "[" {
                while i < n, scalars[i] != "]" { i += 1 }
                if i < n { i += 1 }
            }
        } else if isASCIILetter(next) {
            let start = i
            while i < n, isASCIILetter(scalars[i]) { i += 1 }
            out.append(.command(String(String.UnicodeScalarView(scalars[start ..< i]))))
        } else {
            out.append(.command(String(next)))
            i += 1
        }
    }

    static func isASCIILetter(_ s: UnicodeScalar) -> Bool {
        (s.value >= 0x41 && s.value <= 0x5A) || (s.value >= 0x61 && s.value <= 0x7A)
    }

    static func isASCIIDigit(_ s: UnicodeScalar) -> Bool {
        s.value >= 0x30 && s.value <= 0x39
    }

    // MARK: - Core Sequence & Script Parsing

    mutating func admitNode() -> Bool {
        if MathLimits.budgetAdmits(
            nodes: nodeCount,
            maxNodes: limits.maxNodes,
            depth: depth,
            maxDepth: limits.maxNestingDepth
        ) == 0 {
            exceeded = true
            return false
        }
        nodeCount += 1
        return true
    }

    mutating func enterNesting() -> Bool {
        depth += 1
        if depth > limits.maxNestingDepth {
            exceeded = true
            return false
        }
        return true
    }

    mutating func exitNesting() {
        depth = max(0, depth - 1)
    }

    mutating func parseSequence(stopAt stop: StopCondition?) -> MathNode {
        var items: [MathNode] = []
        while cursor < tokens.count, !exceeded {
            if shouldStop(tokens[cursor], at: stop) { break }
            if let node = parseScriptedAtom() {
                items.append(node)
            }
        }
        return items.count == 1 ? items[0] : .row(items)
    }

    private func shouldStop(_ tok: Token, at stop: StopCondition?) -> Bool {
        switch (stop, tok) {
            case (.closeBrace, .closeBrace): true
            case (.rightDelimiter, .command("right")): true
            case (.endEnvironment, .command("end")): true
            case (.endEnvironment, .alignment), (.endEnvironment, .lineBreak): true
            case (.bracket, .text("]")): true
            default: false
        }
    }

    private mutating func parseScriptedAtom() -> MathNode? {
        guard var base = parsePrimary() else { return nil }
        var sub: MathNode?
        var sup: MathNode?
        var explicitLimits: Bool?

        while cursor < tokens.count, !exceeded {
            switch tokens[cursor] {
                case .command("limits"):
                    explicitLimits = true
                    cursor += 1
                case .command("nolimits"):
                    explicitLimits = false
                    cursor += 1
                case .subscriptOp:
                    cursor += 1
                    sub = parseGroupOrAtom()
                case .superscript:
                    cursor += 1
                    sup = parseGroupOrAtom()
                case .text("'"):
                    cursor += 1
                    var primes = "\u{2032}"
                    while cursor < tokens.count, tokens[cursor] == .text("'") {
                        primes.append("\u{2032}")
                        cursor += 1
                    }
                    let primeNode = MathNode.atom(kind: .ordinary, text: primes)
                    sup = sup.map { .row([$0, primeNode]) } ?? primeNode
                default:
                    return finishScripts(base: base, sub: sub, sup: sup, explicitLimits: explicitLimits)
            }
        }
        base = finishScripts(base: base, sub: sub, sup: sup, explicitLimits: explicitLimits) ?? base
        return exceeded ? nil : base
    }

    private mutating func finishScripts(
        base: MathNode,
        sub: MathNode?,
        sup: MathNode?,
        explicitLimits: Bool?
    ) -> MathNode? {
        guard sub != nil || sup != nil else { return base }
        guard admitNode() else { return nil }
        return .scripts(base: base, sub: sub, sup: sup, limits: explicitLimits ?? Self.nodeTakesLimits(base))
    }

    private static func nodeTakesLimits(_ node: MathNode) -> Bool {
        guard case .atom(let kind, let text, _) = node else { return false }
        if kind == .bigOperator {
            return text != "\u{222B}" && text != "\u{222C}" && text != "\u{222D}" && text != "\u{222E}"
        }
        if kind == .operatorName {
            return ["lim", "lim sup", "lim inf", "max", "min", "sup", "inf", "arg min", "arg max", "det", "gcd", "Pr"]
                .contains(text)
        }
        return false
    }

    mutating func parseGroupOrAtom() -> MathNode {
        guard cursor < tokens.count else { return .row([]) }
        if tokens[cursor] == .openBrace {
            cursor += 1
            guard enterNesting() else { return .row([]) }
            defer { exitNesting() }
            let inner = parseSequence(stopAt: .closeBrace)
            if cursor < tokens.count, tokens[cursor] == .closeBrace { cursor += 1 }
            return inner
        }
        return parsePrimary() ?? .row([])
    }

    mutating func parseRawBracedText() -> String {
        guard cursor < tokens.count else { return "" }
        if tokens[cursor] == .openBrace {
            cursor += 1
            var braceDepth = 1
            var out = ""
            while cursor < tokens.count, braceDepth > 0 {
                switch tokens[cursor] {
                    case .openBrace:
                        braceDepth += 1
                        out.append("{")
                    case .closeBrace:
                        braceDepth -= 1
                        if braceDepth > 0 { out.append("}") }
                    case .text(let s): out.append(s)
                    case .command(let cmd):
                        if cmd == " " {
                            out.append(" ")
                        } else if let entry = MathSymbols.commands[cmd] {
                            out.append(entry.text)
                        } else {
                            out.append(cmd)
                        }
                    case .superscript: out.append("^")
                    case .subscriptOp: out.append("_")
                    case .alignment: out.append("&")
                    case .lineBreak: out.append(" ")
                }
                cursor += 1
            }
            return out
        }
        if case .text(let s) = tokens[cursor] {
            cursor += 1
            return s
        }
        return ""
    }

    mutating func parsePrimary() -> MathNode? {
        guard cursor < tokens.count, admitNode() else { return nil }
        switch tokens[cursor] {
            case .openBrace:
                cursor += 1
                guard enterNesting() else { return nil }
                defer { exitNesting() }
                let inner = parseSequence(stopAt: .closeBrace)
                if cursor < tokens.count, tokens[cursor] == .closeBrace { cursor += 1 }
                return inner
            case .closeBrace, .alignment, .lineBreak:
                cursor += 1
                return nil
            case .superscript, .subscriptOp:
                return .atom(kind: .ordinary, text: "")
            case .text(let s):
                cursor += 1
                return classifyLiteral(s)
            case .command(let name):
                cursor += 1
                return parseCommand(name)
        }
    }

    private func classifyLiteral(_ s: String) -> MathNode {
        guard let first = s.unicodeScalars.first else { return .atom(kind: .ordinary, text: s) }
        if Self.isASCIIDigit(first) { return .atom(kind: .number, text: s) }
        if Self.isASCIILetter(first) { return .atom(kind: .identifier, text: s) }
        switch s {
            case "+": return .atom(kind: .binary, text: "+")
            case "-": return .atom(kind: .binary, text: "\u{2212}")
            case "*", "/": return .atom(kind: .binary, text: s)
            case "=", "<", ">": return .atom(kind: .relation, text: s)
            case "(", "[": return .atom(kind: .open, text: s)
            case ")", "]": return .atom(kind: .close, text: s)
            case ",", ";", ":": return .atom(kind: .punctuation, text: s)
            default: return .atom(kind: .ordinary, text: s)
        }
    }
}
