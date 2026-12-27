//
//  ShareCanvasView.swift
//  wristband
//
//  The story image at 270×480pt: a photo (or the show's colour) with one die-cut sticker on it.
//  Design: design/v8/Share.dc.html. One plain view, used by both the preview and ShareRenderer,
//  so what you see is what you post. No ScrollView, material or blur: ImageRenderer drops them.
//  Dynamic Type, colour scheme and locale are locked.
//

import SwiftUI

struct ShareCanvasView: View {

    let content: ShareContent
    /// ImageRenderer never runs `onAppear`, so an export draws everything already in place.
    var isExport = false

    private var style: BandStyle { content.wristband.style }

    var body: some View {
        ZStack(alignment: .bottom) {
            if !content.isSticker { background }
            VStack(spacing: Spacing.md) {
                sticker
                    .id(content.layout)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                Text("wristband")
                    .font(.wbWordmark(size: 24, relativeTo: .caption))
                    .foregroundStyle(Color.white)
                    .wbStickerKeyline()
            }
            .padding(.bottom, Spacing.xl)
        }
        .frame(width: ShareRenderer.canvasSize.width, height: ShareRenderer.canvasSize.height, alignment: .bottom)
        .wbAnimation(Motion.arrival, value: content.layout)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
        .environment(\.locale, Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - Background

    @ViewBuilder
    private var background: some View {
        if let photo = content.photo {
            Color.clear
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .clipped()
        } else {
            VStack(spacing: 0) {
                BandPattern(pattern: style.pattern, scale: 2.4).frame(height: 190)
                Color.clear
            }
            .background(style.color)
        }
    }

    // MARK: - Stickers

    @ViewBuilder
    private var sticker: some View {
        switch content.layout {
        case .band:  bandSticker
        case .stack: stackSticker
        case .score: scoreSticker
        }
    }

    private var bandSticker: some View {
        WristbandView(wristband: content.wristband, size: .row, variant: .yours)
            .frame(width: 292)
            .fixedSize(horizontal: false, vertical: true)
            .padding(6)
            .background(Color.white, in: .capsule)
            .scaleEffect(0.8)
            .rotationEffect(.degrees(-5))
            .frame(width: ShareRenderer.canvasSize.width, height: 84)
    }

    private var stackSticker: some View {
        VStack(spacing: 0) {
            WristbandTower(bands: content.bands, radiusX: 74, pageColor: .white, dropsIn: !isExport, label: "Your stack")
            Text(content.bands.count == 1 ? "1 show" : "\(content.bands.count) shows")
                .wbType(.statValue)
        }
        .foregroundStyle(Color.wbInk)
        .padding(.horizontal, Spacing.xs)
        .padding(.bottom, Spacing.md)
        .background(Color.white, in: .rect(cornerRadius: Radius.sheet, style: .continuous))
        .rotationEffect(.degrees(3))
    }

    private var scoreSticker: some View {
        VStack(spacing: 0) {
            Text(content.wristband.score.map(String.init) ?? "")
                .wbType(.shareScore)
            Text(content.wristband.eventName)
                .wbType(.pillLabel)
                .textCase(.uppercase)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(Color.wbInk)
        .padding(.horizontal, Spacing.lg)
        .frame(width: 190, height: 190)
        .background(style.color, in: .circle)
        .overlay { Circle().strokeBorder(Color.white, lineWidth: 6) }
        .rotationEffect(.degrees(-6))
    }
}

// MARK: - Previews

private let previewDate = Calendar(identifier: .gregorian)
    .date(from: DateComponents(year: 2026, month: 11, day: 7))!

#Preview("Canvas · all stickers") {
    let long = "An Incredibly Long Event Name That Wraps"
    ScrollView(.horizontal) {
        HStack(spacing: Spacing.sm) {
            ForEach(["Night Fever", long], id: \.self) { name in
                ForEach(ShareLayout.allCases) { layout in
                    ShareCanvasView(content: ShareContent(
                        layout: layout,
                        wristband: Wristband(eventName: name, venueName: "Rogers Place", date: previewDate, score: 9, serial: nil),
                        bands: (0..<8).map { .init(id: UUID(), style: BandStyle(seed: "\($0)")) }
                    ))
                }
            }
        }
    }
}
