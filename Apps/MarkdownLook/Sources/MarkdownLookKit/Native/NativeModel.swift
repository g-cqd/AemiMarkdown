public import AemiMath
public import AemiMermaidScene
public import AemiMermaidSyntax
internal import Foundation
public import SwiftUI

/// A Markdown document as the rows a SwiftUI view lists (ADR 0004, ask roadmap 0199): every container (a quote, an alert, a list item, a footnote) becomes a column of guides at the left of
/// the rows inside it, the way TerminalKit makes prefixes, so nesting is a count of columns of one width and not a tree of views, and a row is a leaf block with the space above it decided.
@available(macOS 26.0, *)
public struct NativeRow: Identifiable, Sendable {
    public let id: Int
    public var guides: [NativeGuide]
    /// The space above the row in em of the body text: what the web page's style sheet gives it, in the em of its own font (a heading's space is in em of the heading).
    public var gap: Double
    public var content: NativeContent
    /// The Markdown the row was read from, for copying.
    public var source = ""
}

/// A column to the left of a row, one indent wide.
@available(macOS 26.0, *)
public enum NativeGuide: Sendable, Equatable {
    /// A quote's bar or an alert's. `continues`: an earlier row is in the same container, so the bar runs on through the space above this one.
    case bar(NativeAlert?, continues: Bool)
    /// The marker of a list item or footnote, on its first row.
    case marker(NativeMarker)
    /// Nothing, under the marker, on the rows after the first.
    case indent
}

@available(macOS 26.0, *)
public enum NativeMarker: Sendable, Equatable {
    /// A bullet, by the depth of bulleted lists around it.
    case bullet(depth: Int)
    case number(String)
    /// A task's box, and where its `[ ]` starts in the source: what a click on it rewrites.
    case task(done: Bool, at: Int)
    case note(String)

    var isTask: Bool { if case .task = self { true } else { false } }
    var isBullet: Bool { if case .bullet = self { true } else { false } }
}

@available(macOS 26.0, *)
public enum NativeAlert: Int, Sendable, Equatable {
    case note = 1
    case tip, important, warning, caution

    public var title: String { ["Note", "Tip", "Important", "Warning", "Caution"][rawValue - 1] }

    /// The symbol before its title: GitHub's icons, as the system's symbols.
    public var symbol: String {
        [
            "info.circle", "lightbulb", "exclamationmark.bubble", "exclamationmark.triangle",
            "exclamationmark.octagon"
        ][rawValue - 1]
    }

    /// Its colour, light and dark, as GitHub's (Primer's accent, success, done, attention and danger foregrounds).
    public var hex: (light: UInt32, dark: UInt32) {
        [
            (0x0969da, 0x4493f8), (0x1a7f37, 0x3fb950), (0x8250df, 0xab7df8), (0x9a6700, 0xd29922),
            (0xd1242f, 0xf85149)
        ][rawValue - 1]
    }
}

@available(macOS 26.0, *)
public enum NativeContent: Sendable {
    case text(NativeText)
    case code(NativeCode)
    case table(NativeTable)
    case diagram(NativeDiagram)
    /// Display math (`$$…$$` or ```` ```math ````) laid out by `AemiMath` into a 2D vector scene.
    case math(NativeMath)
    /// A paragraph that is one image.
    case image(NativeImage)
    /// A document's head, as a panel of its properties.
    case frontMatter(FrontMatterPanel)
    /// A `<details>` disclosure block with an optional `<summary>` label and nested Markdown rows.
    case details(NativeDetails)
    case rule
    /// The short rule above the notes of a document.
    case footnoteRule
}

@available(macOS 26.0, *)
public struct NativeText: Sendable {
    public enum Style: Sendable, Equatable {
        case body
        case heading(Int)
        case alertTitle(NativeAlert)
        case note
    }

    public var string: AttributedString
    public var style: Style
    /// For the last row of a footnote that is referenced, the label to go back to: a link at the right edge of the note.
    public var back: String?
}

@available(macOS 26.0, *)
public struct NativeDetails: Sendable {
    /// The label shown in the disclosure header, styled inline (empty falls back to "Details").
    public var summary: AttributedString
    /// Whether `<details open>` was written.
    public var isOpen: Bool
    /// The rendered rows inside the disclosure.
    public var rows: [NativeRow]

    public init(summary: AttributedString, isOpen: Bool, rows: [NativeRow]) {
        self.summary = summary
        self.isOpen = isOpen
        self.rows = rows
    }
}

@available(macOS 26.0, *)
public struct NativeCode: Sendable {
    /// The language the fence names (empty for none), and the code as it was written, for copying.
    public var language: String
    public var raw: String
    /// The code as shown: tabs expanded, coloured when a scanner knows the language.
    public var shown: AttributedString
    public var isHTML: Bool
}

/// One line inside a table cell: either a task item (drawn with the same real interactive ``NativeCheckbox``
/// used in task lists) or an ordinary text line.
@available(macOS 26.0, *)
public struct NativeTableCellLine: Sendable, Equatable {
    public struct Task: Sendable, Equatable {
        public let done: Bool
        /// Byte offset of the `[` in the Markdown source (for ``NativeMarker/toggle(in:at:)``).
        public let offset: Int

        public init(done: Bool, offset: Int) {
            self.done = done
            self.offset = offset
        }
    }

    public var task: Task?
    public var text: AttributedString

    public init(task: Task? = nil, text: AttributedString) {
        self.task = task
        self.text = text
    }
}

@available(macOS 26.0, *)
public struct NativeTable: Sendable {
    public enum Alignment: Sendable, Equatable { case leading, center, trailing }

    public var alignments: [Alignment]
    public var header: [AttributedString]
    public var rows: [[AttributedString]]
    /// Structured per-cell lines when a body cell contains one or more interactive task checkboxes.
    /// Indexed `[rowIndex][columnIndex]`; `nil` for ordinary cells without task markers.
    public var cellLines: [[[NativeTableCellLine]?]]

    public init(
        alignments: [Alignment],
        header: [AttributedString],
        rows: [[AttributedString]],
        cellLines: [[[NativeTableCellLine]?]] = []
    ) {
        self.alignments = alignments
        self.header = header
        self.rows = rows
        self.cellLines = cellLines
    }
}

@available(macOS 26.0, *)
public enum NativeDiagram: Sendable {
    case scene(DiagramScene)
    case pie(PieDiagram)
}

@available(macOS 26.0, *)
public struct NativeMath: Sendable, Equatable {
    public var source: String
    public var scene: MathScene

    public init(source: String, scene: MathScene) {
        self.source = source
        self.scene = scene
    }
}

/// A document read once into rows.
@available(macOS 26.0, *)
public struct NativeDocument: Sendable {
    public var rows: [NativeRow] = []
    /// The row of each footnote's definition, and of its first reference, by label.
    public var noteRow: [String: Int] = [:]
    public var referenceRow: [String: Int] = [:]

    public init() {}

    /// A document that is one diagram, as a Mermaid file is.
    public init(diagram source: String, settings: ViewerSettings = ViewerSettings()) {
        self = NativeBuilder.diagramDocument(source, settings: settings)
    }
}

/// The scheme of the links inside a document that move to a footnote and back (a footnote's label is percent-encoded after the colon).
@available(macOS 26.0, *)
public enum NativeLink {
    public static let note = "markdownlook-note"
    public static let reference = "markdownlook-ref"

    public static func url(_ scheme: String, label: String) -> URL? {
        URL(string: scheme + ":" + (label.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""))
    }

    /// The label of a note link or a back link, and which it is.
    public static func parse(_ url: URL) -> (scheme: String, label: String)? {
        guard url.scheme == note || url.scheme == reference,
            let label = url.absoluteString.split(separator: ":", maxSplits: 1).last
        else { return nil }
        return (url.scheme ?? "", String(label).removingPercentEncoding ?? "")
    }
}
