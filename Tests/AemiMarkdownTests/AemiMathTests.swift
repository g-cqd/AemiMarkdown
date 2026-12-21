import Testing

@testable import AemiMarkdown
@testable import AemiMath

@Suite("AemiMath LaTeX parser, MathML Core, Unicode, OpenType MATH metrics, and 2D box layout")
struct AemiMathTests {
    @Test func `parses and renders fractions, roots, scripts, operators, accents, and matrices to MathML Core`() throws
    {
        let tex = #"\frac{-b \pm \sqrt{b^2 - 4ac}}{2a}"#
        let expr = try #require(MathParser.parse(tex, display: true))
        let mathml = MathMLRenderer.render(expr)
        #expect(mathml.hasPrefix(#"<math xmlns="http://www.w3.org/1998/Math/MathML" display="block">"#))
        #expect(mathml.contains("<mfrac>"))
        #expect(mathml.contains("<msqrt>"))
        #expect(mathml.contains("<msup>"))
        #expect(mathml.contains("\u{00B1}"))  // ±
        #expect(mathml.hasSuffix("</math>"))

        // Big operator with stacked limits in display style vs sub/sup in inline style
        let sumDisplay = try #require(MathMLRenderer.render(#"\sum_{i=1}^{n} x_i^2"#, display: true))
        #expect(sumDisplay.contains("<munderover>"))
        #expect(sumDisplay.contains("\u{2211}"))
        let sumInline = try #require(MathMLRenderer.render(#"\sum_{i=1}^{n} x_i^2"#, display: false))
        #expect(sumInline.contains("<msubsup>"))

        // Matrix and piecewise cases
        let mat = try #require(MathMLRenderer.render(#"\begin{pmatrix} a & b \\ c & d \end{pmatrix}"#, display: true))
        #expect(mat.contains("<mtable>") && mat.contains("<mtr>") && mat.contains("<mtd>"))
        #expect(mat.contains("(") && mat.contains(")"))

        // MathML XML escaping prevents XSS (CWE-79)
        let hostile = try #require(MathMLRenderer.render(#"\text{<script>alert(1)</script>}"#, display: false))
        #expect(!hostile.contains("<script>"))
        #expect(hostile.contains("&lt;script&gt;"))
    }

    @Test func `renders Unicode inline math and 2D Unicode display math`() throws {
        let inline = try #require(MathUnicodeRenderer.renderInline(#"\alpha^2 + \beta_i \leq \mathbb{R}"#))
        #expect(inline.contains("\u{03B1}\u{00B2}"))  // α²
        #expect(inline.contains("\u{03B2}\u{1D62}"))  // βᵢ
        #expect(inline.contains("\u{2264}"))  // ≤
        #expect(inline.contains("\u{211D}"))  // ℝ

        let lines = try #require(MathUnicodeRenderer.renderDisplayLines(#"\frac{x + 1}{y - 2}"#))
        #expect(lines.count == 3)
        #expect(lines[1].contains("\u{2500}"))  // horizontal fraction bar
    }

    @Test func `refuses Turing-complete TeX macro primitives and enforces nesting/node limits (CWE-400)`() {
        #expect(MathParser.parse(#"\def\x{\x}\x"#) == nil)
        #expect(MathParser.parse(#"\newcommand{\boom}{1}"#) == nil)
        #expect(MathParser.parse(#"\input{/etc/passwd}"#) == nil)

        let deep = String(repeating: "{", count: 80) + "x" + String(repeating: "}", count: 80)
        #expect(MathParser.parse(deep) == nil)

        // Formal budget gate check
        #expect(MathLimits.budgetAdmits(nodes: 0, maxNodes: 10, depth: 0, maxDepth: 10) == 1)
        #expect(MathLimits.budgetAdmits(nodes: 10, maxNodes: 10, depth: 0, maxDepth: 10) == 0)
        #expect(MathLimits.budgetAdmits(nodes: 0, maxNodes: 10, depth: 11, maxDepth: 10) == 0)
        #expect(MathScene.clampedExtent(-5) == 0)
        #expect(MathScene.clampedExtent(42) == 42)
    }

    @Test func `2D TeX box-model layout produces non-negative geometry for fractions, roots, matrices, and limits`()
        throws
    {
        let scene = try #require(
            MathLayout.layout(
                #"f(x) = \int_0^\infty \frac{e^{-x^2}}{\sqrt{\pi}} \, dx + \begin{bmatrix} 1 & 2 \\ 3 & 4 \end{bmatrix}"#
            )
        )
        #expect(scene.width > 0 && scene.ascent > 0 && scene.descent >= 0)
        #expect(!scene.runs.isEmpty)
        #expect(!scene.rules.isEmpty, "fraction bar rule emitted")
        #expect(!scene.polylines.isEmpty, "radical and tall bracket polylines emitted")
    }

    @Test func `AemiMarkdown parses multi-line $$ display math blocks atomically even with blank or list-like lines`()
        throws
    {
        let md = """
            Before

            $$
            f(x) = \\begin{cases}
            x^2 & x \\ge 0 \\\\
            - x & x < 0
            \\end{cases}
            $$

            After
            """
        let doc = MarkdownParser.parse(Array(md.utf8), extensions: .github)
        var mathBlocks: [String] = []
        var inMathBlock = false
        var current: [String] = []
        for event in doc.events {
            switch event {
                case .enter(let n) where n.kind == .codeBlock && n.payload == 2:
                    inMathBlock = true
                    current = []
                case .leaf(let n) where inMathBlock && n.kind == .codeLine:
                    current.append(String(decoding: doc.source[n.range], as: UTF8.self))
                case .exit(let n) where n.kind == .codeBlock && n.payload == 2:
                    inMathBlock = false
                    mathBlocks.append(current.joined(separator: "\n"))
                default:
                    break
            }
        }
        #expect(mathBlocks.count == 1)
        #expect(mathBlocks[0].contains("- x & x < 0"))
        #expect(MathParser.parse(mathBlocks[0], display: true) != nil)
    }
}
