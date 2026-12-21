extension InlineParser {
    /// A `<`: an autolink, raw inline HTML, or the character itself (CommonMark 6.5 and 6.6).
    mutating func angle() {
        let start = position
        if let (end, kind) = Self.autolink(text, at: start) {
            let container = tree.append(InlineNode(kind: .autolink, payload: kind, height: 1))
            tree.append(InlineNode(kind: .text, start: sourceOffset(start + 1), length: end - start - 2), to: container)
            position = end
        } else if let end = Self.rawHTMLEnd(text, at: start) {
            appendPieces(.htmlInline, from: start, to: end)
            position = end
            if isInTableCell, extensions.contains(.taskLists), Self.isHTMLBreak(text, from: start, to: end) {
                readTableTaskMarker()
            }
        } else {
            appendText(start, start + 1)
            position += 1
        }
    }

    /// Adds `text[from ..< to]` as leaves of `kind`, one per line, with a soft break between lines.
    private mutating func appendPieces(_ kind: NodeKind, from: Int, to: Int) {
        var lineStart = from
        for index in from ..< to where text[index] == 0x0A {
            tree.append(InlineNode(kind: kind, start: sourceOffset(lineStart), length: index - lineStart))
            tree.append(InlineNode(kind: .softBreak))
            lineStart = index + 1
        }
        tree.append(InlineNode(kind: kind, start: sourceOffset(lineStart), length: to - lineStart))
    }

    /// Whether `text[from ..< to]` is a `<br>`, `<br/>`, or `<br />` HTML line-break tag (case-insensitive).
    static func isHTMLBreak(_ text: ContiguousArray<UInt8>, from: Int, to: Int) -> Bool {
        guard to - from >= 4, text[from] == UInt8(ascii: "<"), text[to - 1] == UInt8(ascii: ">") else { return false }
        let b1 = text[from + 1] | 0x20
        let b2 = text[from + 2] | 0x20
        guard b1 == UInt8(ascii: "b"), b2 == UInt8(ascii: "r") else { return false }
        var i = from + 3
        while i < to - 1, text[i] == 0x20 || text[i] == 0x09 { i += 1 }
        if i < to - 1, text[i] == UInt8(ascii: "/") { i += 1 }
        return i == to - 1
    }

    /// The index after an autolink that starts at `index` (`<`), and its kind: 0 for a URI, 1 for an email address.
    static func autolink(_ text: ContiguousArray<UInt8>, at index: Int) -> (Int, Int)? {
        var i = index + 1
        guard i < text.count, ASCIIClass.isLetter(text[i]) else { return emailAutolink(text, at: index) }
        let schemeStart = i
        while i < text.count,
            ASCIIClass.isAlphanumeric(text[i]) || [0x2B, 0x2E, 0x2D].contains(text[i])
        { i += 1 }
        guard i - schemeStart >= 2, i - schemeStart <= 32, i < text.count, text[i] == UInt8(ascii: ":") else {
            return emailAutolink(text, at: index)
        }
        i += 1
        while i < text.count {
            let byte = text[i]
            if byte == UInt8(ascii: ">") { return (i + 1, 0) }
            if byte <= 0x20 || byte == UInt8(ascii: "<") || byte == 0x7F { break }
            i += 1
        }
        return emailAutolink(text, at: index)
    }

    /// `. ! # $ % & ' * + / = ? ^ _ ` { | } ~ -`, which an address may hold besides letters and digits.
    private static func isEmailLocalPunctuation(_ byte: UInt8) -> Bool {
        switch byte {
            case 0x21, 0x23 ... 0x27, 0x2A, 0x2B, 0x2D, 0x2E, 0x2F, 0x3D, 0x3F, 0x5E, 0x5F, 0x60, 0x7B ... 0x7E: true
            default: false
        }
    }

    private static func emailAutolink(_ text: ContiguousArray<UInt8>, at index: Int) -> (Int, Int)? {
        var i = index + 1
        let local = i
        while i < text.count, ASCIIClass.isAlphanumeric(text[i]) || isEmailLocalPunctuation(text[i]) {
            i += 1
        }
        guard i > local, i < text.count, text[i] == UInt8(ascii: "@") else { return nil }
        i += 1
        // domain labels: 1 to 63 letters, digits and hyphens, not starting or ending with a hyphen, separated by dots
        while true {
            let labelStart = i
            while i < text.count,
                ASCIIClass.isAlphanumeric(text[i]) || text[i] == UInt8(ascii: "-")
            { i += 1 }
            let length = i - labelStart
            guard length >= 1, length <= 63, text[labelStart] != UInt8(ascii: "-"), text[i - 1] != UInt8(ascii: "-")
            else { return nil }
            if i < text.count, text[i] == UInt8(ascii: ".") {
                i += 1
                continue
            }
            break
        }
        guard i < text.count, text[i] == UInt8(ascii: ">") else { return nil }
        return (i + 1, 1)
    }

    /// The index after a raw HTML construct that starts at `index` (`<`): an open or closing tag, a comment, a processing instruction, a declaration or CDATA.
    static func rawHTMLEnd(_ text: ContiguousArray<UInt8>, at index: Int) -> Int? {
        guard index + 1 < text.count else { return nil }
        func find(_ needle: [UInt8], from: Int) -> Int? {
            guard text.count - from >= needle.count else { return nil }
            var i = from
            while i + needle.count <= text.count {
                if text[i] == needle[0], text[i ..< (i + needle.count)].elementsEqual(needle) {
                    return i + needle.count
                }
                i += 1
            }
            return nil
        }
        func starts(_ prefix: [UInt8]) -> Bool {
            index + prefix.count <= text.count && text[index ..< (index + prefix.count)].elementsEqual(prefix)
        }
        switch text[index + 1] {
            case UInt8(ascii: "!"):
                if starts(Self.emptyComment) { return index + 5 }
                if starts(Self.dashComment) { return index + 6 }
                if starts(Self.commentStart) { return find(Self.commentEnd, from: index + 4) }
                if starts(Self.cdataStart) { return find(Self.cdataEnd, from: index + 9) }
                if index + 2 < text.count, ASCIIClass.isLetter(text[index + 2]) {
                    return find(Self.greaterThan, from: index + 2)
                }
                return nil
            case UInt8(ascii: "?"): return find(Self.instructionEnd, from: index + 2)
            default: return HTMLTagScanner.tag(text, index, text.count)
        }
    }

    private static let emptyComment = Array("<!-->".utf8)
    private static let dashComment = Array("<!--->".utf8)
    private static let commentStart = Array("<!--".utf8)
    private static let commentEnd = Array("-->".utf8)
    private static let cdataStart = Array("<![CDATA[".utf8)
    private static let cdataEnd = Array("]]>".utf8)
    private static let instructionEnd = Array("?>".utf8)
    private static let greaterThan = Array(">".utf8)
}
