//
//  AvatarPickerCircle.swift
//  wristband
//
//  Your photo inside a big wristband (design/v8/You.dc.html). The band turns a notch when a photo
//  lands. It is an image and does not scale with Dynamic Type.
//

import SwiftUI

struct AvatarPickerCircle: View {

    let image: UIImage?
    let isProcessing: Bool
    var style = BandStyle(hue: .pink, pattern: .stripes)

    private static let bandDiameter: CGFloat = 168
    private static let photoDiameter: CGFloat = 128
    private static let stripeCount = 24

    var body: some View {
        ZStack {
            Circle().fill(style.color)
            ForEach(0..<Self.stripeCount, id: \.self) { index in
                Capsule()
                    .fill(Color.wbInk)
                    .frame(width: 7, height: Self.bandDiameter)
                    .rotationEffect(.degrees(Double(index) * 180 / Double(Self.stripeCount)))
            }
            .rotationEffect(.degrees(image == nil ? 0 : 90))
            Circle().fill(Color.wbPaper).frame(width: Self.photoDiameter)
            face
        }
        .frame(width: Self.bandDiameter, height: Self.bandDiameter)
        .clipShape(.circle)
        .overlay { if isProcessing { ProgressView() } }
        .wbAnimation(Motion.arrival, value: image)
    }

    @ViewBuilder
    private var face: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: Self.photoDiameter - 8, height: Self.photoDiameter - 8)
                .clipShape(.circle)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        } else if !isProcessing {
            VStack(spacing: Spacing.xxs) {
                Image(systemName: "camera").imageScale(.large)
                Text("Add photo")
            }
            .wbType(.pillLabel)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(Color.wbInk)
        }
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
