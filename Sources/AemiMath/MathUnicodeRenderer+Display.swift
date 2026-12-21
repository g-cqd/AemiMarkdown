/// 2D Unicode box-art display rendering and super/subscript mappings for ``MathUnicodeRenderer``.
extension MathUnicodeRenderer {
    struct TextBox {
        var lines: [String]
        var baseline: Int
        var width: Int

        static func single(_ text: String) -> TextBox {
            TextBox(lines: [text], baseline: 0, width: text.count)
        }
    }

    static func layoutBox(_ node: MathNode, variant: MathStyleVariant) -> TextBox {
        switch node {
            case .row(let children):
                var boxes: [TextBox] = []
                var prevKind: MathAtomKind?
                for child in children {
                    let b: TextBox
                    if case .atom(let k, let t, let v) = child, k == .binary,
                        prevKind == nil || prevKind == .open || prevKind == .relation || prevKind == .binary
                            || prevKind == .punctuation || prevKind == .bigOperator
                    {
                        b = .single(MathSymbols.styledText(t, variant: v != .normal ? v : variant))
                    } else {
                        b = layoutBox(child, variant: variant)
                    }
                    if b.width > 0 { boxes.append(b) }
                    if case .atom(let k, _, _) = child { prevKind = k } else { prevKind = .ordinary }
                }
                return concatHorizontally(boxes)
            case .fraction(let num, let den, let hasRule):
                return layoutFraction(num: num, den: den, hasRule: hasRule, variant: variant)
            case .root(let index, let radicand):
                return layoutRoot(index: index, radicand: radicand, variant: variant)
            case .scripts(let base, let sub, let sup, let limits):
                return layoutScripts(base: base, sub: sub, sup: sup, limits: limits, variant: variant)
            case .delimited(let open, let close, let body):
                return layoutDelimited(open: open, close: close, body: body, variant: variant)
            case .matrix(let kind, let rows):
                return layoutMatrix(kind: kind, rows: rows, variant: variant)
            case .styled(let innerVariant, let body):
                return layoutBox(body, variant: innerVariant)
            case .displayStyle(_, let body):
                return layoutBox(body, variant: variant)
            default:
                var s = ""
                emitInline(node, variant: variant, into: &s)
                if case .atom(let k, _, _) = node, k == .binary || k == .relation {
                    if !s.hasPrefix(" ") { s = " " + s }
                    if !s.hasSuffix(" ") { s.append(" ") }
                }
                return .single(s)
        }
    }

    private static func layoutFraction(
        num: MathNode,
        den: MathNode,
        hasRule: Bool,
        variant: MathStyleVariant
    ) -> TextBox {
        let top = layoutBox(num, variant: variant)
        let bot = layoutBox(den, variant: variant)
        let w = max(1, max(top.width, bot.width))
        let paddedTop = top.lines.map { center($0, in: w) }
        let paddedBot = bot.lines.map { center($0, in: w) }
        let bar = String(repeating: hasRule ? "\u{2500}" : " ", count: w)
        return TextBox(lines: paddedTop + [bar] + paddedBot, baseline: paddedTop.count, width: w)
    }

    private static func layoutRoot(index: MathNode?, radicand: MathNode, variant: MathStyleVariant) -> TextBox {
        let inner = layoutBox(radicand, variant: variant)
        if inner.lines.count == 1 {
            let prefix =
                index.map {
                    toSuperscript(renderInline(MathExpression(display: false, root: $0, source: "")).trimmingSpaces())
                        ?? ""
                } ?? ""
            return .single("\(prefix)\u{221A}(\(inner.lines[0]))")
        }
        let w = inner.width
        var lines = [" \u{250C}" + String(repeating: "\u{2500}", count: w)]
        for (idx, line) in inner.lines.enumerated() {
            let lead = idx == inner.lines.count - 1 ? "\u{2572}\u{2502}" : " \u{2502}"
            lines.append(lead + padRight(line, to: w))
        }
        return TextBox(lines: lines, baseline: inner.baseline + 1, width: w + 2)
    }

    private static func layoutScripts(
        base: MathNode,
        sub: MathNode?,
        sup: MathNode?,
        limits: Bool,
        variant: MathStyleVariant
    ) -> TextBox {
        if limits {
            let baseBox = layoutBox(base, variant: variant)
            let topLines =
                sup.map { [renderInline(MathExpression(display: false, root: $0, source: "")).trimmingSpaces()] } ?? []
            let botLines =
                sub.map { [renderInline(MathExpression(display: false, root: $0, source: "")).trimmingSpaces()] } ?? []
            let w = max(baseBox.width, topLines.first?.count ?? 0, botLines.first?.count ?? 0) + 1
            let all =
                topLines.map { center($0, in: w) }
                + baseBox.lines.map { center($0, in: w) }
                + botLines.map { center($0, in: w) }
            return TextBox(lines: all, baseline: topLines.count + baseBox.baseline, width: w)
        }
        var inline = ""
        emitInline(.scripts(base: base, sub: sub, sup: sup, limits: limits), variant: variant, into: &inline)
        return .single(inline)
    }

    private static func layoutDelimited(
        open: String,
        close: String,
        body: MathNode,
        variant: MathStyleVariant
    ) -> TextBox {
        let inner = layoutBox(body, variant: variant)
        if inner.lines.count == 1 { return .single(open + inner.lines[0] + close) }
        let h = inner.lines.count
        let leftCol = verticalDelimiter(open, height: h)
        let rightCol = verticalDelimiter(close, height: h)
        let out = (0 ..< h).map { leftCol[$0] + padRight(inner.lines[$0], to: inner.width) + rightCol[$0] }
        let extra = (open.isEmpty ? 0 : 1) + (close.isEmpty ? 0 : 1)
        return TextBox(lines: out, baseline: inner.baseline, width: inner.width + extra)
    }

    private static func layoutMatrix(kind: MathMatrixKind, rows: [[MathNode]], variant: MathStyleVariant) -> TextBox {
        let cellBoxes = rows.map { row in row.map { layoutBox($0, variant: variant) } }
        let colCount = cellBoxes.map(\.count).max() ?? 0
        guard colCount > 0 else { return .single("") }
        var colWidths = Array(repeating: 0, count: colCount)
        for row in cellBoxes {
            for (c, box) in row.enumerated() { colWidths[c] = max(colWidths[c], box.width) }
        }
        var matrixLines: [String] = []
        for row in cellBoxes {
            let paddedCells = (0 ..< colCount)
                .map { c -> TextBox in
                    let b = c < row.count ? row[c] : .single("")
                    return TextBox(
                        lines: b.lines.map { center($0, in: colWidths[c]) },
                        baseline: b.baseline,
                        width: colWidths[c]
                    )
                }
            matrixLines.append(contentsOf: concatHorizontally(paddedCells, separator: "  ").lines)
        }
        let totalW = matrixLines.map(\.count).max() ?? 0
        let (open, close) = kind.delimiters
        if open.isEmpty && close.isEmpty {
            return TextBox(lines: matrixLines, baseline: matrixLines.count / 2, width: totalW)
        }
        let leftCol = verticalDelimiter(open, height: matrixLines.count)
        let rightCol = verticalDelimiter(close, height: matrixLines.count)
        let wrapped = matrixLines.enumerated()
            .map { idx, line in
                leftCol[idx] + " " + padRight(line, to: totalW) + (close.isEmpty ? "" : " " + rightCol[idx])
            }
        return TextBox(lines: wrapped, baseline: wrapped.count / 2, width: wrapped.map(\.count).max() ?? totalW)
    }

    private static func concatHorizontally(_ boxes: [TextBox], separator: String = "") -> TextBox {
        guard !boxes.isEmpty else { return .single("") }
        let above = boxes.map(\.baseline).max() ?? 0
        let below = boxes.map { $0.lines.count - 1 - $0.baseline }.max() ?? 0
        let height = above + 1 + below
        var lines = Array(repeating: "", count: height)
        for (idx, box) in boxes.enumerated() {
            if idx > 0, !separator.isEmpty {
                for r in 0 ..< height { lines[r].append(separator) }
            }
            let topPad = above - box.baseline
            for r in 0 ..< height {
                let src = r - topPad
                let slice = (src >= 0 && src < box.lines.count) ? box.lines[src] : ""
                lines[r].append(padRight(slice, to: box.width))
            }
        }
        return TextBox(lines: lines, baseline: above, width: lines.first?.count ?? 0)
    }

    private static func verticalDelimiter(_ symbol: String, height: Int) -> [String] {
        guard !symbol.isEmpty else { return Array(repeating: "", count: height) }
        guard height > 1 else { return [symbol] }
        let (top, mid, bot): (String, String, String) =
            switch symbol {
                case "(": ("\u{239B}", "\u{239C}", "\u{239D}")
                case ")": ("\u{239E}", "\u{239F}", "\u{23A0}")
                case "[": ("\u{23A1}", "\u{23A2}", "\u{23A3}")
                case "]": ("\u{23A4}", "\u{23A5}", "\u{23A6}")
                case "{": ("\u{23A7}", "\u{23AA}", "\u{23A9}")
                case "}": ("\u{23AB}", "\u{23AA}", "\u{23AD}")
                case "|": ("\u{2502}", "\u{2502}", "\u{2502}")
                case "\u{2016}": ("\u{2551}", "\u{2551}", "\u{2551}")
                default: (symbol, symbol, symbol)
            }
        return (0 ..< height)
            .map { row in
                if row == 0 { return top }
                if row == height - 1 { return bot }
                if symbol == "{", row == height / 2 { return "\u{23A8}" }
                if symbol == "}", row == height / 2 { return "\u{23AC}" }
                return mid
            }
    }

    private static func center(_ s: String, in width: Int) -> String {
        guard s.count < width else { return s }
        let total = width - s.count
        let left = total / 2
        return String(repeating: " ", count: left) + s + String(repeating: " ", count: total - left)
    }

    private static func padRight(_ s: String, to width: Int) -> String {
        guard s.count < width else { return s }
        return s + String(repeating: " ", count: width - s.count)
    }

    private static let superscripts: [Character: Character] = [
        "0": "\u{2070}", "1": "\u{00B9}", "2": "\u{00B2}", "3": "\u{00B3}", "4": "\u{2074}",
        "5": "\u{2075}", "6": "\u{2076}", "7": "\u{2077}", "8": "\u{2078}", "9": "\u{2079}",
        "+": "\u{207A}", "-": "\u{207B}", "\u{2212}": "\u{207B}", "=": "\u{207C}",
        "(": "\u{207D}", ")": "\u{207E}", "n": "\u{207F}", "i": "\u{2071}"
    ]

    private static let subscripts: [Character: Character] = [
        "0": "\u{2080}", "1": "\u{2081}", "2": "\u{2082}", "3": "\u{2083}", "4": "\u{2084}",
        "5": "\u{2085}", "6": "\u{2086}", "7": "\u{2087}", "8": "\u{2088}", "9": "\u{2089}",
        "+": "\u{208A}", "-": "\u{208B}", "\u{2212}": "\u{208B}", "=": "\u{208C}",
        "(": "\u{208D}", ")": "\u{208E}",
        "a": "\u{2090}", "e": "\u{2091}", "h": "\u{2095}", "i": "\u{1D62}", "j": "\u{2C7C}",
        "k": "\u{2096}", "l": "\u{2097}", "m": "\u{2098}", "n": "\u{2099}", "o": "\u{2092}",
        "p": "\u{209A}", "r": "\u{1D63}", "s": "\u{209B}", "t": "\u{209C}", "u": "\u{1D64}",
        "v": "\u{1D65}", "x": "\u{2093}"
    ]

    public static func toSuperscript(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        var out = ""
        for ch in text {
            guard let mapped = superscripts[ch] else { return nil }
            out.append(mapped)
        }
        return out
    }

    public static func toSubscript(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        var out = ""
        for ch in text {
            guard let mapped = subscripts[ch] else { return nil }
            out.append(mapped)
        }
        return out
    }
}
