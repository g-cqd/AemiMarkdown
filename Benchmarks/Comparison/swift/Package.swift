// swift-tools-version: 6.4
import PackageDescription

// The Swift engines of the comparison (Benchmarks/Comparison): AemiMarkdown, swift-markdown, cmark-gfm itself, Foundation's own Markdown and RemodexTextKit. Not part of the library; release only.
let package = Package(
    name: "CompareSwift",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../../.."),
        .package(
            url: "https://github.com/swiftlang/swift-markdown.git",
            revision: "ea1d88be47afe8a731b3971d7b3fb7a3a6db1a5a"
        ),
        .package(
            url: "https://github.com/Emanuele-web04/RemodexTextKit.git",
            revision: "c3b5006ab268e971ed2be6fc1b2e57a080dba81d"
        )
    ],
    targets: [
        .executableTarget(
            name: "CompareSwift",
            dependencies: [
                .product(name: "AemiMarkdown", package: "AemiMarkdown"),
                .product(name: "MarkdownLookKit", package: "AemiMarkdown"),
                .product(name: "Markdown", package: "swift-markdown"),
                .product(name: "RemodexTextKit", package: "RemodexTextKit")
            ]
        )
    ]
)
