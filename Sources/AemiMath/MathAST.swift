internal import Contracts

/// Resource and safety limits for parsing and laying out LaTeX math (CWE-400 / CWE-674).
///
/// Macro expansion primitives (`\def`, `\newcommand`, `\expandafter`, `\loop`, `\input`) are never executed.
public struct MathLimits: Sendable, Equatable {
    public var maxInputBytes: Int
    public var maxNestingDepth: Int
    public var maxNodes: Int
    public var maxMatrixCells: Int

    public init(
        maxInputBytes: Int = 32_768,
        maxNestingDepth: Int = 64,
        maxNodes: Int = 4_096,
        maxMatrixCells: Int = 1_024
    ) {
        self.maxInputBytes = maxInputBytes
        self.maxNestingDepth = maxNestingDepth
        self.maxNodes = maxNodes
        self.maxMatrixCells = maxMatrixCells
    }

    public static let `default` = MathLimits()

    /// Formally verified node-budget admission step: returns `1` iff adding one node keeps the tree
    /// within `[0, maxNodes]` and the nesting depth within `[0, maxDepth]`.
    @Proof(.realizes, .smt2("budgetAdmits"))
    @Spec(
        requires: [
            "nodes >= 0", "maxNodes >= 0",
            "depth >= 0", "maxDepth >= 0"
        ],
        ensures: [
            "result >= 0", "result <= 1",
            "implies(result == 1, nodes < maxNodes && depth <= maxDepth)",
            "implies(nodes >= maxNodes || depth > maxDepth, result == 0)"
        ]
    )
    @inline(never)
    public static func budgetAdmits(nodes: Int, maxNodes: Int, depth: Int, maxDepth: Int) -> Int {
        if nodes < maxNodes && depth <= maxDepth { return 1 }
        return 0
    }
}

/// Math atom classes (TeXbook Ch. 18) governing inter-atom spacing and MathML element tags.
public enum MathAtomKind: UInt8, Sendable, Equatable {
    case ordinary
    case number
    case identifier
    case operatorName
    case bigOperator
    case binary
    case relation
    case open
    case close
    case punctuation
    case space
}

/// Mathematical alphabet / variant styles (`\mathbf`, `\mathbb`, `\mathcal`, `\mathrm`, `\mathit`, `\mathsf`, `\mathtt`, `\mathfrak`).
public enum MathStyleVariant: UInt8, Sendable, Equatable {
    case normal
    case roman
    case italic
    case bold
    case boldItalic
    case blackboard
    case calligraphic
    case fraktur
    case sansSerif
    case monospace
}

/// Accent / over-under embellishment kinds.
public enum MathAccentKind: UInt8, Sendable, Equatable {
    case hat
    case wideHat
    case tilde
    case wideTilde
    case bar
    case overline
    case underline
    case vec
    case dot
    case ddot
    case acute
    case grave
    case breve
    case check
    case overbrace
    case underbrace
}

/// Matrix / alignment environment flavors.
public enum MathMatrixKind: UInt8, Sendable, Equatable {
    case plain
    case paren
    case bracket
    case brace
    case pipe
    case doublePipe
    case cases
    case aligned

    public var delimiters: (open: String, close: String) {
        switch self {
            case .plain, .aligned: ("", "")
            case .paren: ("(", ")")
            case .bracket: ("[", "]")
            case .brace: ("{", "}")
            case .pipe: ("|", "|")
            case .doublePipe: ("\u{2016}", "\u{2016}")
            case .cases: ("{", "")
        }
    }
}

/// Spacing sizes in ems (TeX math glue).
public enum MathSpaceKind: UInt8, Sendable, Equatable {
    case negativeThin
    case thin
    case medium
    case thick
    case quad
    case qquad

    public var emWidth: Double {
        switch self {
            case .negativeThin: -3.0 / 18.0
            case .thin: 3.0 / 18.0
            case .medium: 4.0 / 18.0
            case .thick: 5.0 / 18.0
            case .quad: 1.0
            case .qquad: 2.0
        }
    }
}

/// Parsed LaTeX math AST node.
public indirect enum MathNode: Sendable, Equatable {
    case atom(kind: MathAtomKind, text: String, variant: MathStyleVariant = .normal)
    case text(String)
    case space(MathSpaceKind)
    case row([MathNode])
    case fraction(numerator: MathNode, denominator: MathNode, hasRule: Bool = true)
    case root(index: MathNode?, radicand: MathNode)
    case scripts(base: MathNode, sub: MathNode?, sup: MathNode?, limits: Bool = false)
    case accent(kind: MathAccentKind, base: MathNode)
    case delimited(open: String, close: String, body: MathNode)
    case matrix(kind: MathMatrixKind, rows: [[MathNode]])
    case styled(variant: MathStyleVariant, body: MathNode)
    case displayStyle(display: Bool, body: MathNode)
}

/// Result of parsing a LaTeX math expression.
public struct MathExpression: Sendable, Equatable {
    public let display: Bool
    public let root: MathNode
    public let source: String

    public init(display: Bool, root: MathNode, source: String) {
        self.display = display
        self.root = root
        self.source = source
    }
}
