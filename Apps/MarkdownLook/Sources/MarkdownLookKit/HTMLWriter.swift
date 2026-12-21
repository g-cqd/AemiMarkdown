internal import AemiKernel
internal import AemiMarkdown
internal import AemiMath

/// Walks a document's events once and writes HTML: the open blocks on an explicit stack, an element's start tag held open while the leaves that give it attributes arrive (a list's
/// start number, a link's destination and title). No recursion.
@available(macOS 26.0, *)
struct HTMLWriter {
    /// A block or inline element that is open.
    struct Frame {
        var kind: NodeKind
        /// A list that is tight (and the items in it): its paragraphs are not wrapped.
        var tight = false
        /// The element's name, closed as `</name>`, unless `closing` says otherwise.
        var tag: StaticString = ""
        var closing: StaticString?
    }

    let document: MarkdownDocument
    let options: MarkdownHTMLRenderer
    let embedsDiagramStyle: Bool
    /// The page so far, as UTF-8: appending bytes to it costs what a copy costs, where a `String` checks and re-counts.
    var out = OutputBuffer()
    var stack: [Frame] = []
    /// Whether a start tag is still open (no `>` yet), because attributes may follow.
    var headOpen = false
    var smart = SmartPunctuation()
    var codeDepth = 0
    /// The lines of the code block in progress, joined by line feeds.
    var codeBytes: [UInt8] = []
    var codeLineCount = 0
    var language = ""
    /// The info word as the document wrote it, to find the language by; `language` is the same, escaped, for the class.
    var rawLanguage = ""
    var inCode = false
    var isMathBlock = false
    var inInlineMath = false
    var inlineMathDisplay = false
    var inlineMathBuffer = ""
    var tableBody = false
    var headerRow = false
    var cellTag = "td"
    /// Where the table in progress begins in `out`; its cells' offsets are counted from there, and it is rewritten in place when it ends, its columns sized.
    var tableStart = 0
    var tableLayout = TableLayout()
    /// The kind of the autolink being written (the payload of its node), or nil outside one.
    var autolinkKind: Int?
    /// Footnotes: the labels referenced so far (the first reference of each carries the id its definition links back to), the label of the definition being written, and whether the
    /// section that holds a run of definitions is open.
    var referenced: Set<String> = []
    var currentFootnote = ""
    var inFootnotes = false
    var pendingSpaces = 0
    /// Open `<details>` disclosure panels (kept strictly balanced with `stack`).
    var detailsFrames: [DetailsFrame] = []
    /// Suppresses `<p>…</p>` wrapper when a paragraph is the text of a split `<summary>\n\nTitle\n\n</summary>`.
    var inlineSummaryParagraph = false

    init(document: MarkdownDocument, options: MarkdownHTMLRenderer, embedsDiagramStyle: Bool) {
        self.document = document
        self.options = options
        self.embedsDiagramStyle = embedsDiagramStyle
        // About a quarter more than the source on the corpus (1.26); the buffer doubles if a document needs more.
        out.reserveCapacity(document.source.count + document.source.count / 3)
    }

    /// The page's content, closed: UTF-8 by construction (the escaper writes only well-formed sequences, the rest is ASCII literals and the diagram and highlighter output).
    mutating func finishBytes() -> [UInt8] {
        closeHead()
        while !stack.isEmpty { closeFrame() }
        closeAllDetails()
        closeFootnotes()
        return out.array
    }

    mutating func finish() -> String { String(decoding: finishBytes(), as: UTF8.self) }

    mutating func closeHead() {
        if headOpen {
            out.append(0x3E)
            headOpen = false
        }
    }

    func text(_ range: Range<Int>) -> String { String(decoding: document.source[range], as: UTF8.self) }

    mutating func handle(_ event: MarkdownEvent) {
        if case .leaf(let node) = event, node.kind == .text, headOpen, stack.last?.kind == .codeSpan {
            // A short code span is kept on one line: it would break at a hyphen, in `--flag`.
            if node.range.count <= 40 { out += " data-n" }
        }
        if case .leaf(let node) = event {
            switch node.kind {
                case .listStart, .linkDestination, .linkTitle:
                    attribute(node)
                    return
                default: break
            }
        }
        if case .leaf(let node) = event, node.kind == .footnoteLabel, headOpen {
            currentFootnote = text(node.range)
            out += " id=\"fn-\(Self.anchor(currentFootnote))\""
        }
        closeHead()
        // A run of footnote definitions at the top level sits in one section under a rule; anything else at the top level ends it.
        if stack.isEmpty, inFootnotes {
            switch event {
                case .enter(let node) where node.kind != .footnoteDefinition: closeFootnotes()
                case .leaf: closeFootnotes()
                default: break
            }
        }
        switch event {
            case .enter(let node): enter(node)
            case .exit(let node): exit(node)
            case .leaf(let node): leaf(node)
        }
    }

    /// A definition opens its section if it is the first of a run; its id is written when the label arrives, which is the next event.
    private mutating func enterFootnote() {
        if stack.isEmpty, !inFootnotes {
            out += "<section class=\"footnotes\">\n"
            inFootnotes = true
        }
        currentFootnote = ""
        open(.footnoteDefinition, "div", attributes: " class=\"footnote\"", headOpen: true)
    }

    mutating func closeFootnotes() {
        guard inFootnotes else { return }
        out += "</section>\n"
        inFootnotes = false
    }

    /// An id or fragment for a footnote label: letters and digits as they are, every other byte as `_` and two hex digits, so two labels never share one and nothing needs escaping.
    static func anchor(_ label: String) -> String {
        var result = ""
        for byte in label.utf8 {
            if (0x30 ... 0x39).contains(byte) || (0x41 ... 0x5A).contains(byte) || (0x61 ... 0x7A).contains(byte) {
                result.unicodeScalars.append(Unicode.Scalar(byte))
            } else {
                result += "_" + String(byte, radix: 16, uppercase: true)
            }
        }
        return result
    }

    static let headingTags: [StaticString] = ["h1", "h2", "h3", "h4", "h5", "h6"]

    private mutating func open(
        _ node: NodeKind,
        _ tag: StaticString,
        attributes: StaticString = "",
        closing: StaticString? = nil,
        tight: Bool = false,
        headOpen keep: Bool = false
    ) {
        out.append(0x3C)
        out += tag
        if attributes.utf8CodeUnitCount > 0 { out += attributes }
        if keep { headOpen = true } else { out.append(0x3E) }
        stack.append(Frame(kind: node, tight: tight, tag: tag, closing: closing))
    }

    private mutating func enterList(_ node: MarkdownNode) {
        let flags = ListFlags(rawValue: node.payload)
        let tag: StaticString = flags.contains(.ordered) ? "ol" : "ul"
        let attributes: StaticString = flags.contains(.tight) ? " class=\"tight\"" : ""
        open(
            .list,
            tag,
            attributes: attributes,
            tight: flags.contains(.tight),
            headOpen: flags.contains(.ordered)
        )
    }

    private mutating func enterTableCell(_ node: MarkdownNode) {
        smart = SmartPunctuation()
        let tag: StaticString = headerRow ? "th" : "td"
        let alignment: StaticString =
            switch node.payload {
                case 2: " class=\"c\""
                case 3: " class=\"r\""
                default: ""
            }
        tableLayout.startCell(at: out.count - tableStart + 1 + tag.utf8CodeUnitCount)
        open(.tableCell, tag, attributes: alignment)
        tableLayout.cellStart = out.count - tableStart
    }

    mutating func enter(_ node: MarkdownNode) {
        if !detailsFrames.isEmpty, isBlockKind(node.kind), node.kind != .htmlBlock, node.kind != .frontMatter,
            let top = detailsFrames.last, stack.count == top.stackDepth
        {
            if prepareDetailsForBlock(kind: node.kind) {
                smart = SmartPunctuation()
                inlineSummaryParagraph = true
                stack.append(Frame(kind: .paragraph, closing: ""))
                return
            }
        }
        switch node.kind {
            case .paragraph:
                smart = SmartPunctuation()
                open(.paragraph, "p")
            case .heading:
                smart = SmartPunctuation()
                open(.heading, Self.headingTags[Swift.min(6, Swift.max(1, node.payload)) - 1])
            case .blockQuote:
                if (1 ... 5).contains(node.payload) {
                    let kind = ["note", "tip", "important", "warning", "caution"][node.payload - 1]
                    out +=
                        "<div class=\"alert \(kind)\"><p class=\"alert-title\">\(kind.prefix(1).uppercased() + kind.dropFirst())</p>\n"
                    stack.append(Frame(kind: .blockQuote, closing: "</div>\n"))
                } else {
                    open(.blockQuote, "blockquote")
                    out += "\n"
                }
            case .list: enterList(node)
            case .listItem:
                open(.listItem, "li", tight: stack.last?.tight == true)
            case .codeBlock, .htmlBlock:
                inCode = true
                isMathBlock = node.kind == .codeBlock && node.payload == 2
                codeBytes = []
                codeLineCount = 0
                language = ""
                rawLanguage = ""
                stack.append(Frame(kind: node.kind, closing: ""))
            case .frontMatter:
                // Its lines are kept, for a head that is shown as code.
                inCode = true
                codeBytes = []
                codeLineCount = 0
                rawLanguage = FrontMatterPanel.language(of: document)
                language = rawLanguage
                stack.append(Frame(kind: .frontMatter, closing: ""))
            case .table:
                tableBody = false
                tableStart = out.count
                tableLayout = TableLayout()
                open(.table, "table", closing: "</table>\n")
                out += "\n"
            case .tableRow:
                tableLayout.column = 0
                headerRow = node.payload == 1
                if headerRow {
                    out += "<thead>"
                } else if !tableBody {
                    tableBody = true
                    out += "<tbody>"
                }
                open(.tableRow, "tr", closing: headerRow ? "</tr></thead>" : "</tr>")
            case .tableCell: enterTableCell(node)
            case .footnoteDefinition: enterFootnote()
            case .emphasis: open(.emphasis, "em")
            case .strong: open(.strong, "strong")
            case .strikethrough: open(.strikethrough, "del")
            case .codeSpan:
                codeDepth += 1
                open(.codeSpan, "code", headOpen: true)
            case .math:
                inInlineMath = true
                inlineMathDisplay = node.payload == 1
                inlineMathBuffer = ""
            case .link: open(.link, "a", closing: "</a>", headOpen: true)
            case .image: open(.image, "span", attributes: " class=\"image\"", closing: "</span>", headOpen: true)
            case .autolink: autolinkKind = node.payload
            default: break
        }
    }

    mutating func exit(_ node: MarkdownNode) {
        switch node.kind {
            case .footnoteDefinition:
                if referenced.contains(currentFootnote) {
                    out +=
                        "<a class=\"back\" href=\"#fnref-\(Self.anchor(currentFootnote))\" aria-label=\"Back to the text\">\u{21A9}\u{FE0E}</a>"
                }
                closeFrame()
                out += "\n"
            case .codeBlock, .htmlBlock: finishCode(isHTML: node.kind == .htmlBlock)
            case .frontMatter: finishFrontMatter()
            case .autolink: autolinkKind = nil
            case .table:
                if tableBody { out += "</tbody>" }
                closeFrame()
                // The table is rewritten where it stands, inside its wrapper, with each cell's attribute put in.
                let markup = out.bytes(from: tableStart)
                out.truncate(to: tableStart)
                out += "<div class=\"table-wrap\(tableLayout.isWide ? " wide" : "")\">"
                tableLayout.apply(to: markup[...], into: &out)
                out += "</div>\n"
            case .codeSpan:
                codeDepth -= 1
                closeFrame()
            case .math:
                inInlineMath = false
                let tex = inlineMathBuffer
                inlineMathBuffer = ""
                if let mathml = MathMLRenderer.render(tex, display: inlineMathDisplay) {
                    out += mathml
                } else {
                    out += "<code class=\"math\">"
                    HTMLEscaper.escape(Array(tex.utf8), into: &out)
                    out += "</code>"
                }
            case .listItem, .list, .blockQuote, .tableRow, .tableCell, .heading, .paragraph:
                if node.kind == .tableCell {
                    tableLayout.endCell(bytes: out.bytes(from: tableStart + tableLayout.cellStart), from: 0)
                }
                closeFrame()
                if [.listItem, .blockQuote, .tableRow, .tableCell, .heading].contains(node.kind) { out += "\n" }
            default: closeFrame()
        }
    }

    private func isBlockKind(_ kind: NodeKind) -> Bool {
        switch kind {
            case .paragraph, .heading, .blockQuote, .list, .codeBlock, .table, .footnoteDefinition, .thematicBreak:
                true
            default: false
        }
    }

    mutating func closeFrame() {
        closeDetailsAbove(stackDepth: stack.count - 1)
        guard let frame = stack.popLast() else { return }
        if frame.kind == .paragraph, inlineSummaryParagraph { inlineSummaryParagraph = false }
        if let closing = frame.closing {
            out += closing
        } else {
            out.append(0x3C)
            out.append(0x2F)
            out += frame.tag
            out.append(0x3E)
        }
    }
}
