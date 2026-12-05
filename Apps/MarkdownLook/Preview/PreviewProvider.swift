import Foundation
import MarkdownLookKit
import QuickLookUI
import UniformTypeIdentifiers

/// The Quick Look preview for Markdown and Mermaid files: delegates rendering to `MarkdownLookKit`.
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let (title, page) = try QuickLookMarkdownSupport.previewHTML(for: request.fileURL)
        let reply = QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 800, height: 800)) { reply in
            reply.stringEncoding = .utf8
            return Data(page.utf8)
        }
        reply.title = title
        return reply
    }
}
