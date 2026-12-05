#if canImport(CoreGraphics) && canImport(CoreText)
    public import CoreGraphics
    internal import CoreText
    public import Foundation

    /// Shared Quick Look preview/thumbnail rendering for Markdown and Mermaid files.
    @available(macOS 26.0, *)
    public enum QuickLookMarkdownSupport {
        /// Default byte cap when reading a document for an HTML preview (8 MiB).
        public static let defaultPreviewByteLimit = 8 << 20
        /// Default byte cap when reading a document for a CoreText thumbnail (64 KiB).
        public static let defaultThumbnailByteLimit = 65_536

        /// Renders a bounded HTML page for a Markdown or Mermaid file URL.
        public static func previewHTML(
            for fileURL: URL,
            preferencesDomain: String? = nil,
            byteLimit: Int = defaultPreviewByteLimit
        ) throws -> (title: String, html: String) {
            let handle = try FileHandle(forReadingFrom: fileURL)
            defer { try? handle.close() }
            let bytes = Array(try handle.read(upToCount: byteLimit) ?? Data())
            let title = fileURL.lastPathComponent
            let lower = title.lowercased()
            let isDiagram = lower.hasSuffix(".mmd") || lower.hasSuffix(".mermaid")
            var renderer = MarkdownHTMLRenderer()
            renderer.settings =
                if let preferencesDomain {
                    ViewerSettings.current(domain: preferencesDomain)
                } else {
                    ViewerSettings.current()
                }
            let html =
                isDiagram ? renderer.diagramPage(bytes, title: title) : renderer.page(markdown: bytes, title: title)
            return (title, html)
        }

        /// Draws a Markdown or Mermaid file thumbnail into `context`, scaling for pixel-vs-point contexts.
        public static func drawThumbnail(
            for fileURL: URL,
            in context: CGContext,
            size: CGSize,
            byteLimit: Int = defaultThumbnailByteLimit
        ) -> Bool {
            guard let handle = try? FileHandle(forReadingFrom: fileURL),
                let data = try? handle.read(upToCount: byteLimit)
            else { return false }
            try? handle.close()
            let device = context.convertToDeviceSpace(CGSize(width: 1, height: 1))
            let wanted = context.width > 0 ? Double(context.width) / size.width : device.width
            if device.width > 0, abs(wanted - device.width) > 0.01 {
                let factor = wanted / device.width
                context.scaleBy(x: factor, y: factor)
            }
            let lower = fileURL.lastPathComponent.lowercased()
            if lower.hasSuffix(".mmd") || lower.hasSuffix(".mermaid") {
                return DiagramThumbnail.draw(Array(data), in: context, size: size)
            }
            drawMarkdownPage(String(decoding: data, as: UTF8.self), in: context, size: size)
            return true
        }

        private static func drawMarkdownPage(_ text: String, in context: CGContext, size: CGSize) {
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(origin: .zero, size: size))
            let margin = size.width * 0.08
            let baseSize = max(size.width * 0.036, 4)
            var y = size.height - margin
            var inFence = false
            for raw in text.split(separator: "\n", omittingEmptySubsequences: false).prefix(48) {
                let line = String(raw)
                if line.hasPrefix("```") || line.hasPrefix("~~~") {
                    inFence.toggle()
                    continue
                }
                let heading = inFence ? 0 : line.prefix(while: { $0 == "#" }).count
                let fontSize: CGFloat
                let font: CTFont
                let shown: String
                if heading > 0, heading <= 6, line.dropFirst(heading).first == " " {
                    fontSize = baseSize * (heading == 1 ? 1.55 : heading == 2 ? 1.3 : 1.15)
                    font = CTFontCreateWithName("SFProDisplay-Semibold" as CFString, fontSize, nil)
                    shown = String(line.dropFirst(heading + 1))
                } else if inFence || line.hasPrefix("|") {
                    fontSize = baseSize * 0.85
                    font = CTFontCreateWithName("SFMono-Regular" as CFString, fontSize, nil)
                    shown = line
                } else {
                    fontSize = baseSize
                    font = CTFontCreateWithName("SFProText-Regular" as CFString, fontSize, nil)
                    shown = line
                }
                y -= fontSize * 1.3
                if y < margin { break }
                guard let attributed = CFAttributedStringCreateMutable(nil, 0) else { continue }
                CFAttributedStringReplaceString(attributed, CFRange(location: 0, length: 0), shown as CFString)
                let range = CFRange(location: 0, length: CFAttributedStringGetLength(attributed))
                CFAttributedStringSetAttribute(attributed, range, kCTFontAttributeName, font)
                CFAttributedStringSetAttribute(
                    attributed,
                    range,
                    kCTForegroundColorAttributeName,
                    CGColor(gray: heading > 0 ? 0.1 : 0.3, alpha: 1)
                )
                let ctLine = CTLineCreateWithAttributedString(attributed)
                let width = size.width - margin * 2
                let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…") as CFAttributedString)
                let fitted = CTLineCreateTruncatedLine(ctLine, width, .end, ellipsis) ?? ctLine
                context.textPosition = CGPoint(x: margin, y: y)
                CTLineDraw(fitted, context)
            }
        }
    }
#endif
