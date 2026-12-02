public import AemiFrontMatter
public import AemiHMMMLCore

/// A parsed document: the source bytes and the two tapes that name them (ADR-0001).
///
/// A value of this type is a snapshot. It shares storage with the parser that made it, copy-on-write, so holding one while the parser
/// appends costs a copy; read it and let it go.
public struct MarkdownDocument: Sendable {
    /// The input, as the parser received it. Every range in the tapes indexes this array.
    public let source: ContiguousArray<UInt8>
    let blocks: SlotTape
    let inlines: SlotTape
    let index: SlotTape
    let stamps: SlotTape
    public let diagnostics: MarkdownDiagnostics
    /// Where the top-level blocks that may still change begin on the block tape.
    let finalBefore: Int
    /// The document's head (``MarkdownExtensions/frontMatter``): its format, and where it and its content are in ``source``. It is
    /// also the first top-level block, a ``NodeKind/frontMatter``.
    public let frontMatter: FrontMatter?

    init(
        source: ContiguousArray<UInt8>,
        blocks: SlotTape,
        inlines: SlotTape,
        index: SlotTape,
        stamps: SlotTape,
        diagnostics: MarkdownDiagnostics,
        finalBefore: Int,
        frontMatter: FrontMatter? = nil
    ) {
        self.source = source
        self.blocks = blocks
        self.inlines = inlines
        self.index = index
        self.stamps = stamps
        self.diagnostics = diagnostics
        self.finalBefore = finalBefore
        self.frontMatter = frontMatter
    }

    /// The head read in its language (YAML, TOML or JSON), recovering: a Markdown document never fails to read, so what is broken in
    /// its head is in the reading's diagnostics, with offsets in ``source``. Nil without a head.
    public func readFrontMatter(limits: MarkupLimits = .default) -> FrontMatter.Reading? {
        guard let frontMatter else { return nil }
        // Recovering never throws.
        return try? frontMatter.read(from: source, policy: .recovering, limits: limits)
    }

    /// The document in order, as enter, exit and leaf events.
    public var events: MarkdownEvents { MarkdownEvents(blocks: blocks, inlines: inlines) }

    /// The top-level blocks, each with an identity that does not change while the document grows and whether it is final.
    public var topLevelBlocks: MarkdownBlocks {
        MarkdownBlocks(blocks: blocks, blockIndex: index, stamps: stamps, finalBefore: finalBefore)
    }

    /// How many top-level blocks the document has.
    /// - Complexity: O(1).
    public var blockCount: Int { index.count / BlockIndex.slotsPerBlock }

    /// The top-level blocks from the one at `ordinal` on, in order: a host that drew the first blocks of a growing document starts after them, not at the beginning.
    /// - Complexity: O(1) to start, then O(1) per block.
    public func blocks(from ordinal: Int) -> MarkdownBlocks {
        MarkdownBlocks(
            blocks: blocks,
            blockIndex: index,
            stamps: stamps,
            finalBefore: finalBefore,
            startingAt: Swift.max(0, ordinal)
        )
    }

    /// The top-level block at `ordinal`, or nil outside the document.
    /// - Complexity: O(1).
    public func block(at ordinal: Int) -> MarkdownBlock? {
        guard ordinal >= 0, ordinal < blockCount else { return nil }
        var walk = blocks(from: ordinal)
        return walk.next()
    }

    /// The ordinal of the top-level block whose source holds the byte at `offset`, or, for a byte between blocks (blank lines), of the block before it;
    /// nil before the first block or in a document with none.
    /// - Complexity: O(log n) in the number of top-level blocks.
    public func blockOrdinal(containing offset: Int) -> Int? {
        var low = 0
        var high = blockCount - 1
        var found: Int?
        while low <= high {
            let middle = (low + high) / 2
            if BlockIndex.start(index[middle * BlockIndex.slotsPerBlock]) <= offset {
                found = middle
                low = middle + 1
            } else {
                high = middle - 1
            }
        }
        return found
    }

    /// The walk over one top-level block, as ``events`` walks the whole document.
    public func events(of block: MarkdownBlock) -> MarkdownEvents {
        MarkdownEvents(blocks: blocks, inlines: inlines, slots: block.slots)
    }

    /// Byte offsets where each top-level block piece starts (`0`, then the start of each subsequent
    /// non-empty top-level block), suitable for block-aware three-way merging and chunking.
    /// - Complexity: O(the number of top-level blocks).
    public var topLevelBlockStarts: [Int] {
        guard !source.isEmpty else { return [] }
        var starts = [0]
        var first = true
        for block in topLevelBlocks where !block.sourceRange.isEmpty {
            defer { first = false }
            let start = block.sourceRange.lowerBound
            if !first, start > starts[starts.count - 1] { starts.append(start) }
        }
        return starts
    }

    /// Plain text of the document's first Markdown heading (ATX or Setext), ignoring YAML/TOML/JSON
    /// front matter and `#` comments inside fenced code blocks, or `nil` when the document has no
    /// non-empty heading.
    public var firstHeadingText: String? {
        var insideHeading = false
        var textBytes: [UInt8] = []
        for event in events {
            switch event {
                case .enter(let node) where node.kind == .heading:
                    insideHeading = true
                case .exit(let node) where node.kind == .heading:
                    var lo = 0
                    var hi = textBytes.count
                    while lo < hi,
                        textBytes[lo] == 0x20 || textBytes[lo] == 0x09 || textBytes[lo] == 0x0A
                            || textBytes[lo] == 0x0D
                    {
                        lo += 1
                    }
                    while hi > lo,
                        textBytes[hi - 1] == 0x20 || textBytes[hi - 1] == 0x09
                            || textBytes[hi - 1] == 0x0A || textBytes[hi - 1] == 0x0D
                    {
                        hi -= 1
                    }
                    if lo < hi { return String(decoding: textBytes[lo ..< hi], as: UTF8.self) }
                    insideHeading = false
                    textBytes.removeAll(keepingCapacity: true)
                case .leaf(let node) where insideHeading:
                    switch node.kind {
                        case .text, .codeSpan:
                            if !node.range.isEmpty {
                                textBytes.append(contentsOf: source[node.range])
                            }
                        case .softBreak, .hardBreak:
                            textBytes.append(0x20)
                        default:
                            break
                    }
                default:
                    break
            }
        }
        return nil
    }

    /// How many slots the block tape holds. For tests and benchmarks.
    public var blockSlotCount: Int { blocks.count }
    /// How many slots the inline tape holds. For tests and benchmarks.
    public var inlineSlotCount: Int { inlines.count }
}
