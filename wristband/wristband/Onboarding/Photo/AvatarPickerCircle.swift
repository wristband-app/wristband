//
//  AvatarPickerCircle.swift
//  wristband
//
//  F9-02b: the 132pt photo circle of V4Photo.dc.html. Dashed outline and person glyph when
//  empty, the picked image when set, a spinner while processing, and a camera badge.
//  132 / 52 / 40 / 20 are HTML values (2026-11-14 rule); the circle is an image and does not
//  scale with Dynamic Type.
//

import SwiftUI

struct AvatarPickerCircle: View {

    let image: UIImage?
    let isProcessing: Bool

    private static let diameter: CGFloat = 132   // V4Photo: width/height 132px
    private static let glyphWidth: CGFloat = 52  // V4Photo: svg 52px
    private static let badgeDiameter: CGFloat = 40
    private static let badgeGlyphWidth: CGFloat = 20
    private static let badgeRing: CGFloat = 3    // V4Photo: box-shadow 0 0 0 3px
    private static let badgeInset: CGFloat = 2   // V4Photo: right/bottom 2px

    var body: some View {
        circle
            .frame(width: Self.diameter, height: Self.diameter)
            .overlay { if isProcessing { ProgressView() } }
            .overlay(alignment: .bottomTrailing) { badge }
    }

    @ViewBuilder
    private var circle: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: Self.diameter, height: Self.diameter)
                .clipShape(Circle())
        } else {
            Circle()
                .fill(Color.wbFill)
                .overlay {
                    Circle().strokeBorder(Color.wbDashedStroke, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .overlay {
                    Image(systemName: "person")
                        .resizable()
                        .scaledToFit()
                        .frame(width: Self.glyphWidth)
                        .fontWeight(.light)
                        .foregroundStyle(Color.wbDashedStroke)
                }
        }
    }

    private var badge: some View {
        Circle()
            .fill(Color.wbInk)
            .frame(width: Self.badgeDiameter, height: Self.badgeDiameter)
            .overlay {
                Image(systemName: "camera")
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.badgeGlyphWidth)
                    .foregroundStyle(Color.wbPaper)
            }
            .background(Circle().fill(Color.wbPaper).padding(-Self.badgeRing))
            .offset(x: -Self.badgeInset, y: -Self.badgeInset)
    }
}

#if DEBUG
#Preview("AvatarPickerCircle — empty") {
    AvatarPickerCircle(image: nil, isProcessing: false)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("AvatarPickerCircle — picked") {
    AvatarPickerCircle(image: PreviewImage.sample, isProcessing: false)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("AvatarPickerCircle — processing") {
    AvatarPickerCircle(image: nil, isProcessing: true)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

/// Preview-only stand-in for a picked photo.
enum PreviewImage {
    static var sample: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 264, height: 264)).image { context in
            UIColor(Color.wbInkMuted).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 264, height: 264))
            UIColor(Color.wbDashedStroke).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 82, y: 50, width: 100, height: 100))
            context.cgContext.fillEllipse(in: CGRect(x: 32, y: 170, width: 200, height: 160))
        }
    }
}
#endif
