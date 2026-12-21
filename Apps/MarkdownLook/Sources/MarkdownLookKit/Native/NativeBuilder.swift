internal import AemiLexers
public import AemiMarkdown
internal import AemiMath
internal import AemiMermaidLayout
internal import AemiMermaidScene
internal import AemiMermaidSyntax
internal import Foundation
internal import SwiftUI

@available(macOS 26.0, *)
extension NativeDocument {
    /// Reads `document` into rows in one pass, with an explicit stack of the open containers.
    public init(_ document: MarkdownDocument, settings: ViewerSettings = ViewerSettings()) {
        var builder = NativeBuilder(document: document, settings: settings)
        for event in document.events { builder.handle(event) }
        self = builder.finish()
    }
}

/// One open container.
@available(macOS 26.0, *)
struct Frame {
    enum Kind {
        case quote(NativeAlert?)
        case list(ordered: Bool, tight: Bool, parenthesis: Bool, depth: Int)
        case item
        case note
    }

    var kind: Kind
    /// For a list, the number of its next item.
    var number = 1
    /// For an item or a note, the marker it takes on its first row, and whether it has.
    var marker: NativeMarker?
    var markerUsed = false
    /// For a quote, whether a row has been put in it.
    var hasRows = false
    /// The space above the first row inside this container, if it is not the first thing in its parent.
    var gapForFirst: Double?
    /// For a container, what the last block put in it was.
    var last: Sibling?
    var tight = false
    var label = ""
    var firstRowPending = false
}

@available(macOS 26.0, *)
struct NativeBuilder {
    let document: MarkdownDocument
    let settings: ViewerSettings
    private var result = NativeDocument()
    var frames: [Frame] = []
    var rootLast: Sibling?
    private var notesStarted = false
    private var inline: NativeInline?
    private var leafKind: NodeKind?
    private var leafPayload = 0
    var code: CodeState?
    var table: TableState?
    private var cell: NativeInline?
    private var inNotes = false
    /// Open `<details>` containers collecting child rows.
    var detailsStack: [DetailsState] = []
    /// The source bytes the leaves of the block being read name, and the source to give its row when that is not the lines they are on.
    var span: Range<Int>?
    var pendingSource: String?

    init(document: MarkdownDocument, settings: ViewerSettings) {
        self.document = document
        self.settings = settings
    }

    mutating func finish() -> NativeDocument {
        flushOpenDetails()
        return result
    }

    /// A document that is one diagram (a Mermaid file): its row, or its source as code when the engine does not draw it.
    static func diagramDocument(_ source: String, settings: ViewerSettings) -> NativeDocument {
        var document = NativeDocument()
        let content: NativeContent
        if settings.drawsDiagrams, let diagram = diagram(source) {
            content = .diagram(diagram)
        } else {
            let builder = NativeBuilder(document: MarkdownParser.parse([]), settings: settings)
            content = .code(
                NativeCode(
                    language: "",
                    raw: source,
                    shown: builder.shown(source, language: "", isHTML: true),
                    isHTML: true
                )
            )
        }
        document.rows = [NativeRow(id: 0, guides: [], gap: 0, content: content, source: source)]
        return document
    }

    mutating func handle(_ event: MarkdownEvent) {
        if case .leaf(let node) = event, !node.range.isEmpty { widen(node.range) }
        switch event {
            case .enter(let node): enter(node)
            case .exit(let node): exit(node)
            case .leaf(let node): leaf(node)
        }
    }

    // MARK: Events

    private mutating func enter(_ node: MarkdownNode) {
        if inline != nil || cell != nil {
            if cell != nil { cell?.enter(node) } else { inline?.enter(node) }
            return
        }
        switch node.kind {
            case .paragraph, .heading:
                inline = NativeInline(smartPunctuation: settings.smartPunctuation)
                leafKind = node.kind
                leafPayload = node.payload
            case .blockQuote: enterQuote(alert: NativeAlert(rawValue: node.payload))
            case .list:
                let flags = ListFlags(rawValue: node.payload)
                let depth = frames.count { if case .list(let ordered, _, _, _) = $0.kind { !ordered } else { false } }
                var frame = Frame(
                    kind: .list(
                        ordered: flags.contains(.ordered),
                        tight: flags.contains(.tight),
                        parenthesis: flags.contains(.parenthesis),
                        depth: depth
                    )
                )
                frame.gapForFirst = containerGap(.list)
                frames.append(frame)
            case .listItem: enterItem()
            case .footnoteDefinition: enterNote()
            case .codeBlock, .htmlBlock, .frontMatter: code = codeState(for: node)
            case .table: table = TableState(alignments: [])
            case .tableRow: table?.isHeader = node.payload == 1
            case .tableCell:
                cell = NativeInline(smartPunctuation: settings.smartPunctuation)
                // The columns are the header row's cells.
                let aligned = alignment(node.payload)
                if table?.isHeader == true { table?.alignments.append(aligned) }
            default: break
        }
    }

    private mutating func exit(_ node: MarkdownNode) {
        if inline != nil || cell != nil, node.kind != .paragraph, node.kind != .heading, node.kind != .tableCell {
            if cell != nil { cell?.exit(node) } else { inline?.exit(node) }
            return
        }
        switch node.kind {
            case .paragraph, .heading:
                guard let finished = inline else { return }
                inline = nil
                if node.kind == .paragraph, let image = finished.soleImage {
                    emit(.image(image), kind: .prose)
                    return
                }
                if node.kind == .paragraph, let tex = finished.soleDisplayMath,
                    let scene = MathLayout.layout(tex, display: true, metrics: NativeMathFont.metrics)
                {
                    emit(.math(NativeMath(source: tex, scene: scene)), kind: .box)
                    return
                }
                emitText(
                    finished,
                    style: node.kind == .heading ? .heading(Swift.min(6, Swift.max(1, node.payload))) : .body
                )
            case .tableCell:
                if let finished = cell, var state = table {
                    if state.isHeader {
                        state.header.append(finished.string)
                    } else {
                        state.current.append(finished.string)
                    }
                    table = state
                }
                cell = nil
            case .tableRow:
                if var state = table {
                    if !state.isHeader { state.rows.append(state.current) }
                    state.current = []
                    table = state
                }
            case .table: exitTable()
            case .codeBlock, .htmlBlock, .frontMatter: exitLines(node.kind)
            case .blockQuote, .list: closeContainer()
            case .listItem:
                closeContainer()
                if let list = frames.indices.last, case .list = frames[list].kind { frames[list].number += 1 }
            case .footnoteDefinition: exitNote()
            default: break
        }
    }

    private mutating func leaf(_ node: MarkdownNode) {
        let document = self.document
        if cell != nil {
            cell?.leaf(node, in: document)
            return
        }
        if inline != nil {
            if node.kind == .taskMarker {
                setTask(done: node.payload == 1, at: node.range.lowerBound)
            } else {
                inline?.leaf(node, in: document)
            }
            return
        }
        switch node.kind {
            case .thematicBreak: emit(.rule, kind: .rule)
            case .listStart:
                if let list = frames.indices.last, case .list = frames[list].kind { frames[list].number = node.value }
            case .footnoteLabel:
                let label = String(decoding: document.source[node.range], as: UTF8.self)
                if let note = frames.indices.last {
                    frames[note].label = label
                    frames[note].marker = .note(label)
                }
            case .infoString:
                let word = document.source[node.range].prefix { $0 != 0x20 && $0 != 0x09 }
                let language = String(decoding: document.decode(word.startIndex ..< word.endIndex), as: UTF8.self)
                code?.language = language
            case .virtualSpaces: code?.pendingSpaces = node.value
            case .codeLine:
                let spaces = code?.pendingSpaces ?? 0
                let line =
                    String(repeating: " ", count: spaces) + String(decoding: document.source[node.range], as: UTF8.self)
                code?.lines.append(line)
                code?.pendingSpaces = 0
            default: break
        }
    }

    // MARK: Containers

    /// What the innermost container is to the blocks in it, for the space between them.
    private var flow: Spacing.Flow {
        guard let frame = frames.last, case .item = frame.kind else { return Spacing.Flow() }
        return Spacing.Flow(tight: frame.tight, inItem: true)
    }

    /// The space between items of the innermost list.
    private var itemStep: Double {
        for frame in frames.reversed() {
            if case .list(_, let tight, _, _) = frame.kind { return tight ? Spacing.small : Spacing.gap }
        }
        return Spacing.gap
    }

    private var lastChild: Sibling? { frames.isEmpty ? rootLast : frames[frames.count - 1].last }

    /// The space above a container that follows something at its level: its own, which the first block inside it shares (the larger of the two shows, as margins that meet do).
    private func containerGap(_ sibling: Sibling) -> Double? {
        let value = Spacing.margin(after: lastChild, this: sibling, flow: flow, itemStep: itemStep)
        return value > 0 ? value : nil
    }

    private mutating func enterQuote(alert: NativeAlert?) {
        var frame = Frame(kind: .quote(alert))
        frame.gapForFirst = containerGap(.box)
        frames.append(frame)
        guard let alert else { return }
        var title = NativeInline(smartPunctuation: false)
        title.appendPlain(alert.title)
        emitText(title, style: .alertTitle(alert))
    }

    private mutating func enterItem() {
        guard let list = frames.last, case .list(let ordered, let isTight, let parenthesis, let depth) = list.kind
        else {
            frames.append(Frame(kind: .item))
            return
        }
        var item = Frame(kind: .item)
        item.tight = isTight
        item.gapForFirst = containerGap(.item)
        item.marker = ordered ? .number("\(list.number)\(parenthesis ? ")" : ".")") : .bullet(depth: depth)
        frames.append(item)
    }

    /// The notes at the end of a document sit under a short rule, a row of their own, in a section of a smaller font: `padding-top` of a box, then the notes a step apart.
    private mutating func enterNote() {
        var note = Frame(kind: .note)
        let top = frames.isEmpty
        let scale = Spacing.notesScale
        if top, !notesStarted {
            notesStarted = true
            emit(.footnoteRule, kind: .notes)
            note.gapForFirst = Spacing.box * scale - 1.5 / Double(settings.textSize)
        } else if top {
            note.gapForFirst = Spacing.small * scale
        }
        note.firstRowPending = true
        frames.append(note)
    }

    private mutating func exitNote() {
        guard let note = frames.last else { return }
        if result.referenceRow[note.label] != nil, let last = result.rows.indices.last,
            case .text(var text) = result.rows[last].content
        {
            text.back = note.label
            result.rows[last].content = .text(text)
        }
        closeContainer()
    }

    private mutating func closeContainer() {
        guard let closed = frames.popLast() else { return }
        // Close any `<details>` that opened inside the container that just ended.
        while let top = detailsStack.last, top.frameDepth > frames.count {
            closeOneDetails()
        }
        let sibling: Sibling =
            switch closed.kind {
                case .quote: .box
                case .list: .list
                case .item, .note: .item
            }
        if frames.isEmpty { rootLast = sibling } else { frames[frames.count - 1].last = sibling }
    }

    private mutating func setTask(done: Bool, at offset: Int) {
        if let item = frames.lastIndex(where: { if case .item = $0.kind { true } else { false } }),
            !frames[item].markerUsed
        {
            frames[item].marker = .task(done: done, at: offset)
        }
    }

    // MARK: Rows

    private func alignment(_ payload: Int) -> NativeTable.Alignment {
        payload == 2 ? .center : (payload == 3 ? .trailing : .leading)
    }

    private mutating func emitText(_ text: NativeInline, style: NativeText.Style) {
        var inline = text
        var style = style
        if style == .body, frames.contains(where: { if case .note = $0.kind { true } else { false } }) { style = .note }
        // A task marker with nothing after it, or an empty paragraph: nothing to show, but the marker still counts as used by the row.
        if inline.isEmpty, style == .body { inline.appendPlain("") }
        for label in inline.notes where result.referenceRow[label] == nil { pendingReferences.append(label) }
        let kind: Sibling =
            switch style {
                case .heading(let level): .heading(level)
                case .alertTitle: .title
                default: .prose
            }
        emit(.text(NativeText(string: inline.string, style: style)), kind: kind)
    }

    private var pendingReferences: [String] = []

    /// Puts a row in the document (or inside the innermost open `<details>`): its guides from the open containers, and the space above it from what came before.
    mutating func emit(_ content: NativeContent, kind: Sibling) {
        if captureDetailsSummaryIfAwaiting(content) { return }
        let baseDepth = detailsStack.last?.frameDepth ?? 0
        let (guides, rawGap) = collectGuides(from: baseDepth, kind: kind)
        let source = takeSource(for: content)
        if appendToDetailsIfOpen(
            content,
            guides: guides,
            rawGap: rawGap,
            source: source,
            kind: kind,
            baseDepth: baseDepth
        ) {
            return
        }
        let gap = result.rows.isEmpty ? 0 : rawGap
        let id = result.rows.count
        result.rows.append(NativeRow(id: id, guides: guides, gap: gap, content: content, source: source))
        for label in pendingReferences where result.referenceRow[label] == nil { result.referenceRow[label] = id }
        pendingReferences = []
        if let note = frames.lastIndex(where: { if case .note = $0.kind { true } else { false } }),
            frames[note].firstRowPending
        {
            frames[note].firstRowPending = false
            result.noteRow[frames[note].label] = id
        }
        if frames.isEmpty { rootLast = kind } else { frames[frames.count - 1].last = kind }
    }
}

@available(macOS 26.0, *)
extension NativeBuilder {
    private mutating func captureDetailsSummaryIfAwaiting(_ content: NativeContent) -> Bool {
        guard let top = detailsStack.indices.last, detailsStack[top].awaitingSummaryText,
            case .text(let text) = content
        else { return false }
        if !detailsStack[top].summary.characters.isEmpty { detailsStack[top].summary += AttributedString(" ") }
        detailsStack[top].summary += text.string
        let source = takeSource(for: content)
        if !source.isEmpty { detailsStack[top].sources.append("<summary>\(source)</summary>") }
        return true
    }

    private mutating func appendToDetailsIfOpen(
        _ content: NativeContent,
        guides: [NativeGuide],
        rawGap: Double,
        source: String,
        kind: Sibling,
        baseDepth: Int
    ) -> Bool {
        guard let top = detailsStack.indices.last else { return false }
        let gap = detailsStack[top].rows.isEmpty ? 0 : rawGap
        let id = detailsStack[top].rows.count
        detailsStack[top].rows.append(NativeRow(id: id, guides: guides, gap: gap, content: content, source: source))
        if !source.isEmpty { detailsStack[top].sources.append(source) }
        pendingReferences = []
        if frames.count <= baseDepth { rootLast = kind } else { frames[frames.count - 1].last = kind }
        return true
    }

    mutating func collectGuides(from baseDepth: Int, kind: Sibling) -> ([NativeGuide], Double) {
        var guides: [NativeGuide] = []
        var gap = Spacing.margin(after: lastChild, this: kind, flow: flow, itemStep: itemStep)
        for index in baseDepth ..< frames.count {
            switch frames[index].kind {
                case .quote(let alert):
                    guides.append(.bar(alert, continues: frames[index].hasRows))
                    frames[index].hasRows = true
                case .item, .note:
                    if frames[index].markerUsed {
                        guides.append(.indent)
                    } else {
                        guides.append(.marker(frames[index].marker ?? .bullet(depth: 0)))
                        frames[index].markerUsed = true
                    }
                case .list: break
            }
            if let first = frames[index].gapForFirst {
                gap = Swift.max(gap, first)
                frames[index].gapForFirst = nil
            }
        }
        return (guides, gap)
    }
}
