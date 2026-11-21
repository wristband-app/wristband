//
//  ShareRenderer.swift
//  wristband
//
//  Renders a ShareLayout to a 1080×1920 transparent PNG with ImageRenderer.
//  ImageRenderer drops ScrollViews and NavigationStacks, so the canvas is a plain view.
//

import SwiftUI

enum ShareRenderer {

    /// Canvas in points. Times `scale` gives exactly 1080×1920 px (integer scale, no rounding).
    static let canvasSize = CGSize(width: 180, height: 320)
    static let scale: CGFloat = 6

    static func render(layout: ShareLayout, wristband: Wristband) -> SharedStoryImage? {
        let renderer = ImageRenderer(content: ShareCanvasView(layout: layout, wristband: wristband))
        renderer.proposedSize = ProposedViewSize(canvasSize)
        renderer.scale = scale
        renderer.isOpaque = false
        guard let uiImage = renderer.uiImage, let data = uiImage.pngData() else { return nil }
        return SharedStoryImage(data: data, uiImage: uiImage, eventName: wristband.eventName)
    }
}
