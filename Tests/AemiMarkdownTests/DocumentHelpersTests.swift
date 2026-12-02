import AemiMarkdown
import Testing

@Suite("MarkdownDocument top-level block starts & first heading extraction")
struct DocumentHelpersTests {
    @Test func `firstHeadingText ignores front matter and fenced code comments`() {
        let md = """
            ---
            title: Ignored front matter
            ---

            ```bash
            # Not a heading inside fenced code
            echo hi
            ```

            # Real *Document* `Title`

            ## Second heading
            """
        let doc = MarkdownParser.parse(Array(md.utf8), extensions: [.frontMatter])
        #expect(doc.firstHeadingText == "Real Document Title")
    }

    @Test func `topLevelBlockStarts partitions document byte-for-byte without gaps`() {
        let md = "First paragraph.\n\n## Heading\n\nSecond paragraph.\n"
        let bytes = Array(md.utf8)
        let doc = MarkdownParser.parse(bytes)
        let starts = doc.topLevelBlockStarts
        #expect(starts.count == 3)
        #expect(starts[0] == 0)
        var rejoined: [UInt8] = []
        for i in starts.indices {
            let end = i + 1 < starts.count ? starts[i + 1] : bytes.count
            rejoined.append(contentsOf: bytes[starts[i] ..< end])
        }
        #expect(rejoined == bytes)
    }
}
