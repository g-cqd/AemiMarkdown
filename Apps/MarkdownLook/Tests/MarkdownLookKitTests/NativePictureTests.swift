import AemiMarkdown
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import MarkdownLookKit

/// A page drawn for a picture (`ImageRenderer`, as Sunset's hover cards take one) showed no tables and no code: a picture
/// leaves out what a scroll view holds (the owner, 2026-12-02: "previews seem to not render the tables in markdown
/// documents"). Drawn for a picture, a table and a code block are drawn without their scroll view.
@MainActor @Suite("A page drawn for a picture", .serialized)
struct NativePictureTests {
    /// How many pixels of the page's picture are ink, dark on its white ground, from the column `x` to the right edge.
    private func ink(_ source: String, from x: Int = 0) throws -> Int {
        let document = NativeDocument(MarkdownParser.parse(Array(source.utf8)))
        let page = NativeDocumentColumn(document: document, settings: ViewerSettings())
            .drawnForPicture()
            .frame(width: 480, height: 320, alignment: .topLeading)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn)
        return stride(from: 0, to: pixels.count, by: 4)
            .count { ($0 / 4) % width >= x && Int(pixels[$0]) + Int(pixels[$0 + 1]) + Int(pixels[$0 + 2]) < 3 * 110 }
    }

    @Test func `a table and a code block are in the picture`() throws {
        _ = NSApplication.shared
        #expect(try ink("") == 0, "an empty page has no ink")
        let table = try ink("| Name | Value |\n| --- | --- |\n| Alpha | One |\n| Beta | Two |")
        #expect(table > 200, "the table's cells are drawn (ink: \(table))")
        let code = try ink("```swift\nlet answer = forty + two\n```")
        #expect(code > 150, "the code is drawn (ink: \(code))")
        // The page is 480 points wide and its margins 2.5 em (40 points at 16): a long line is cut at the block's edge.
        let long = "```\n" + String(repeating: "x", count: 200) + "\n```"
        #expect(try ink(long) > 150 && ink(long, from: 470) == 0, "a long line stays inside the page")
    }
}
