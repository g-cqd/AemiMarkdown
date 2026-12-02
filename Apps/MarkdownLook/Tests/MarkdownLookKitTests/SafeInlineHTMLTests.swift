import AemiMarkdown
import Foundation
import SwiftUI
import Testing

@testable import MarkdownLookKit

/// Comments, `<sub>` and `<sup>` were shown as their source in Sunset's documents (the owner, 2026-12-02: "comment and sub
/// and sup html tags are not supported by our markdown rendering"). Both views now hide a comment and set `sub` and `sup`
/// text below and above the line; a tag with an attribute, or any other, stays literal.
@MainActor @Suite("Comments, sub and sup")
struct SafeInlineHTMLTests {
    private func html(_ source: String) -> String {
        MarkdownHTMLRenderer().body(MarkdownParser.parse(Array(source.utf8)))
    }

    private func rows(_ source: String) -> [NativeRow] {
        NativeDocument(MarkdownParser.parse(Array(source.utf8))).rows
    }

    private func paragraph(_ source: String) throws -> AttributedString {
        let first = try #require(rows(source).first)
        guard case .text(let text) = first.content else {
            Issue.record("expected a paragraph, got \(first.content)")
            return AttributedString()
        }
        return text.string
    }

    @Test func `a comment shows nothing, inline or as a block of its own`() throws {
        let source =
            "before <!-- hidden --> after\n\n<!--\nA note to the editor.\n-->\n\n<!-- one --> <!-- two -->\n\nend"
        let out = html(source)
        #expect(!out.contains("hidden") && !out.contains("editor") && !out.contains("one") && !out.contains("&lt;!--"))
        #expect(out.contains("before  after") && out.contains("<p>end</p>"))
        let native = rows(source)
        #expect(native.count == 2, "the paragraphs only: \(native.map(\.content))")
        #expect(
            String(try paragraph(source).characters) == "before after",
            "the spaces at its sides as one, as a page has it"
        )
    }

    @Test func `a block that holds more than comments is shown as it is written`() {
        let source = "<!-- kept --> <b>shown</b>"
        #expect(html(source).contains("&lt;b&gt;shown"))
        guard case .code(let code) = rows(source).first?.content else {
            Issue.record("expected the block as source")
            return
        }
        #expect(code.isHTML && code.raw == source)
    }

    @Test func `sub and sup are set below and above the line, in any case, and close where they are closed`() throws {
        let source = "H<sub>2</sub>O and E = mc<SUP>2</SUP>, x<sup>a<sub>b</sub>c</sup>d"
        let out = html(source)
        #expect(out.contains("H<sub>2</sub>O") && out.contains("mc<sup>2</sup>"))
        #expect(out.contains("x<sup>a<sub>b</sub>c</sup>d"))
        let text = try paragraph(source)
        #expect(String(text.characters) == "H2O and E = mc2, xabcd")
        let shifted = text.runs.compactMap { run in run[ScriptKey.self].map { (String(text[run.range].characters), $0) }
        }
        #expect(shifted.map(\.0) == ["2", "2", "a", "b", "c"])
        #expect(shifted.map(\.1) == [.sub, .sup, .sup, .sub, .sup])
    }

    @Test(arguments: ["<sub class=\"x\">", "<sup onclick=\"y\">", "<span>", "<subscript>", "<!-- open"])
    func `a tag with an attribute or another tag stays literal`(tag: String) {
        let out = html("a \(tag) b")
        #expect(out.contains("&lt;"), "\(out)")
        #expect(!out.contains("<sub") && !out.contains("<sup"))
    }
}
