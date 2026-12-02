public import SwiftUI

extension EnvironmentValues {
    /// The page is drawn for a picture, not shown in a window.
    @Entry var drawnForPicture = false
}

extension View {
    /// Draws a native page for a picture taken with `ImageRenderer`, which leaves out what a scroll view holds: tables and
    /// code blocks are drawn whole, without their sideways scroll, cut at the page's edge.
    /// - Returns: The view, its tables and code blocks drawn without scrolling.
    @available(macOS 26.0, *)
    public func drawnForPicture() -> some View {
        environment(\.drawnForPicture, true)
    }
}
