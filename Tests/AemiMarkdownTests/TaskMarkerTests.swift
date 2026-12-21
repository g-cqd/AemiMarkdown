import Testing

@testable import AemiMarkdown

/// A task list marker needs a space or a tab after it on its own line (cmark-gfm 0.29.0.gfm.13, found by the differential test). Expected HTML is
/// cmark-gfm's.
@Suite("A task list marker needs white space after it")
struct TaskMarkerTests {
    @Test(arguments: [
        ("- [x]\n", "<ul>\n<li>[x]</li>\n</ul>\n"),
        ("- [x] \n", "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> </li>\n</ul>\n"),
        ("- [x]\t\n", "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> </li>\n</ul>\n"),
        ("- [ ]   \n", "<ul>\n<li><input type=\"checkbox\" disabled=\"\" /> </li>\n</ul>\n"),
        ("- [x]\n  foo\n", "<ul>\n<li>[x]\nfoo</li>\n</ul>\n"),
        ("+    [x]\n", "<ul>\n<li>[x]</li>\n</ul>\n"),
        ("- [x] a\n", "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> a</li>\n</ul>\n")
    ])
    func `renders as cmark-gfm does`(markdown: String, html: String) {
        #expect(SpecHTMLRenderer.html(of: MarkdownParser.parse(Array(markdown.utf8), extensions: .gfm)) == html)
    }

    @Test func `a marker at the end of a streamed piece waits for what follows it`() {
        var parser = MarkdownParser(extensions: .gfm)
        parser.append(Array("- [x]".utf8))
        let before = SpecHTMLRenderer.html(of: parser.snapshot())
        parser.append(Array(" done\n".utf8))
        parser.finish()
        #expect(before == "<ul>\n<li>[x]</li>\n</ul>\n")
        #expect(SpecHTMLRenderer.html(of: parser.snapshot()).contains("checkbox"))
    }

    /// Where the marker is in the source: what a view that checks it off rewrites (Sunset, 2026-11-17: the boxes are to be
    /// the system's checkboxes, which a click toggles).
    @Test func `a task marker's range is its three bytes in the source`() {
        let source = "# T\n\n- [ ] one\n  * [x] two\n1. [X] three\n"
        let document = MarkdownParser.parse(Array(source.utf8), extensions: .gfm)
        var markers: [(Range<Int>, Int)] = []
        for case .leaf(let node) in document.events where node.kind == .taskMarker {
            markers.append((node.range, node.payload))
        }
        let bytes = Array(source.utf8)
        #expect(markers.map { String(decoding: bytes[$0.0], as: UTF8.self) } == ["[ ]", "[x]", "[X]"])
        #expect(markers.map(\.1) == [0, 1, 1])
    }

    @Test func `checkbox markers and bullet-prefixed checkbox lists parse inside table cells`() {
        let source = """
            | Status | Tasks |
            | --- | --- |
            | [x] | [ ] Write tests<br>[x] Run CI |
            | [ ] | - [x] First<br>- [ ] Second |
            """
        let document = MarkdownParser.parse(Array(source.utf8), extensions: .gfm)
        var markers: [(String, Int)] = []
        let bytes = Array(source.utf8)
        for case .leaf(let node) in document.events where node.kind == .taskMarker {
            markers.append((String(decoding: bytes[node.range], as: UTF8.self), node.payload))
        }
        #expect(markers.map(\.0) == ["[x]", "[ ]", "[x]", "[ ]", "[x]", "[ ]"])
        #expect(markers.map(\.1) == [1, 0, 1, 0, 1, 0])
        let html = SpecHTMLRenderer.html(of: document)
        #expect(html.contains("<input type=\"checkbox\" checked=\"\" disabled=\"\" />"))
        #expect(html.contains("<input type=\"checkbox\" disabled=\"\" />"))
    }
}
