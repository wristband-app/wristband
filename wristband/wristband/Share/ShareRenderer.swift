//
//  ShareRenderer.swift
//  wristband
//
//  Renders a ShareContent to a 1080×1920 PNG with ImageRenderer.
//  ImageRenderer drops ScrollViews and NavigationStacks, so the canvas is a plain view.
//

import SwiftUI

enum ShareRenderer {

    /// Canvas in points. Times `scale` gives exactly 1080×1920 px (integer scale, no rounding).
    static let canvasSize = CGSize(width: 270, height: 480)
    static let scale: CGFloat = 4

    static func render(_ content: ShareContent) -> SharedStoryImage? {
        let renderer = ImageRenderer(content: ShareCanvasView(content: content, isExport: true))
        renderer.proposedSize = ProposedViewSize(canvasSize)
        renderer.scale = scale
        renderer.isOpaque = false
        guard let uiImage = renderer.uiImage, let data = uiImage.pngData() else { return nil }
        return SharedStoryImage(data: data, uiImage: uiImage, eventName: content.wristband.eventName)
    }
}
