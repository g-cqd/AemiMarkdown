internal import Foundation

/// The inline tags both views interpret besides `<br>` (ADR-0004): a comment, which shows nothing, and `<sub>` and `<sup>`,
/// opened or closed, in any ASCII case and with no attribute. Anything else stays literal text.
@available(macOS 26.0, *)
extension SafeHTML {
    /// Text set below or above the line.
    enum Script: Hashable, Sendable {
        case sub
        case sup

        var name: String {
            self == .sub ? "sub" : "sup"
        }
    }

    enum InlineTag: Equatable {
        case lineBreak
        case comment
        case script(Script, opens: Bool)
    }

    /// What an inline HTML node is, when it is one of the tags interpreted; nil otherwise.
    static func inlineTag(_ bytes: ArraySlice<UInt8>) -> InlineTag? {
        if isLineBreak(bytes) { return .lineBreak }
        if isComment(bytes) { return .comment }
        let closing = bytes.dropFirst().first == 0x2F
        for script in [Script.sub, .sup] where equalsIgnoringCase(bytes, "<\(closing ? "/" : "")\(script.name)>") {
            return .script(script, opens: !closing)
        }
        return nil
    }

    /// A whole comment: `<!--` to `-->`, `<!-->` and `<!--->` included (the parser gives an inline comment as one node).
    static func isComment(_ bytes: ArraySlice<UInt8>) -> Bool {
        guard bytes.starts(with: Array("<!--".utf8)) else { return false }
        let rest = bytes.dropFirst(4)
        return rest.elementsEqual([0x3E]) || rest.elementsEqual([0x2D, 0x3E])
            || (rest.count >= 3 && rest.suffix(3).elementsEqual(Array("-->".utf8)))
    }

    /// An HTML block that holds only comments and the space between them: it shows nothing.
    /// - Complexity: O(raw.utf8.count).
    static func isOnlyComments(_ raw: String) -> Bool {
        let bytes = Array(raw.utf8)
        var index = 0
        var found = false
        while index < bytes.count {
            if isSpace(bytes[index]) {
                index += 1
                continue
            }
            guard bytes[index...].starts(with: Array("<!--".utf8)) else { return false }
            guard let end = commentEnd(bytes, from: index) else { return false }
            found = true
            index = end
        }
        return found
    }

    /// Where the comment starting at `start` ends (after its `-->`; `<!-->` and `<!--->` are whole comments), or nil when
    /// it does not.
    private static func commentEnd(_ bytes: [UInt8], from start: Int) -> Int? {
        var index = start + 4
        if index < bytes.count, bytes[index] == 0x3E { return index + 1 }
        if index + 1 < bytes.count, bytes[index] == 0x2D, bytes[index + 1] == 0x3E { return index + 2 }
        while index + 2 < bytes.count {
            if bytes[index] == 0x2D, bytes[index + 1] == 0x2D, bytes[index + 2] == 0x3E { return index + 3 }
            index += 1
        }
        return nil
    }
}
