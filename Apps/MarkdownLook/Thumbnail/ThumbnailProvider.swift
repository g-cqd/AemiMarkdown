import CoreGraphics
import Foundation
import MarkdownLookKit
import QuickLookThumbnailing

/// The Quick Look thumbnail for Markdown and Mermaid files: delegates drawing to `MarkdownLookKit`.
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(
        for request: QLFileThumbnailRequest,
        completionHandler handler: @escaping (QLThumbnailReply?, (any Error)?) -> Void
    ) {
        let page = CGSize(width: request.maximumSize.width * 0.77, height: request.maximumSize.height)
        let url = request.fileURL
        let reply = QLThumbnailReply(contextSize: page) { context in
            QuickLookMarkdownSupport.drawThumbnail(for: url, in: context, size: page)
        }
        handler(reply, nil)
    }
}
