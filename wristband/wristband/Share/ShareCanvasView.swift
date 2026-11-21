//
//  ShareCanvasView.swift
//  wristband
//
//  The three export layouts (V4Share tiles) at 180×320pt. One plain view, used by both the
//  tile previews and ShareRenderer, so the tile always matches the export.
//  No ScrollView, NavigationStack, material or blur: ImageRenderer drops them and soft alpha
//  edges make stickers look dirty. The one shadow is `wbStickerKeyline` (1pt, tight), which keeps
//  white text legible on light backgrounds. Dynamic Type, colour scheme and locale are locked.
//

import SwiftUI

struct ShareCanvasView: View {

    let layout: ShareLayout
    let wristband: Wristband

    private static let sideInset: CGFloat = 14 // V4Share score layout: left 14px

    var body: some View {
        ZStack {
            switch layout {
            case .wristband: wristbandLayout
            case .score:     scoreLayout
            case .mini:      miniLayout
            }
        }
        .frame(width: ShareRenderer.canvasSize.width, height: ShareRenderer.canvasSize.height)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
        .environment(\.locale, Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - wristband

    private var wristbandLayout: some View {
        ZStack {
            WristbandView(wristband: wristband, size: .hero, variant: .yours, pageColor: .clear)
                .frame(width: 320) // V4Share: band drawn at 320pt then scaled
                .fixedSize(horizontal: false, vertical: true)
                .rotationEffect(.degrees(-6))
                .scaleEffect(0.46)
            wordmark(size: 13).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14)
        }
    }

    // MARK: - score

    private var scoreLayout: some View {
        ZStack(alignment: .topLeading) {
            wordmark(size: 11, alignment: .leading)
                .padding(.leading, Self.sideInset)
                .padding(.top, Self.sideInset)
            VStack(alignment: .leading, spacing: 0) {
                if layout.showsScore(for: wristband), let score = wristband.score {
                    Text("\(score)")
                        .wbType(.shareScore)
                        .foregroundStyle(Color.wbOrangeOnNight)
                        .frame(height: 64) // V4Share: line-height 64px under a 76pt digit
                }
                // The orange digit stays without a keyline; only the white text gets one.
                VStack(alignment: .leading, spacing: 0) {
                    Text(wristband.eventName)
                        .wbType(.shareName)
                        .textCase(.uppercase)
                        .lineLimit(2)
                    Text(ShareLayout.scoreMeta(venue: wristband.venueName, date: wristband.date))
                        .wbType(.shareMeta)
                        .opacity(0.85)
                        .lineLimit(1)
                }
                .foregroundStyle(Color.white)
                .wbStickerKeyline()
                .padding(.top, 8)
            }
            .padding(.horizontal, Self.sideInset)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    // MARK: - mini

    private var miniLayout: some View {
        ZStack {
            ShareMiniPanel(wristband: wristband)
            wordmark(size: 13).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14)
        }
    }

    private func wordmark(size: CGFloat, alignment: Alignment = .center) -> some View {
        Text("wristband")
            .font(.wbWordmark(size: size, relativeTo: .caption))
            .foregroundStyle(Color.white)
            .wbStickerKeyline()
            .frame(maxWidth: .infinity, alignment: alignment)
    }
}

// MARK: - ShareMiniPanel

/// The outlined panel of the `mini` export layout. It is a share-only graphic (no band surface,
/// notches or barcode), not a wristband, so it deliberately does not go through WristbandView.
private struct ShareMiniPanel: View {

    let wristband: Wristband

    var body: some View {
        VStack(spacing: 6) {
            ThreeRingMark(topStroke: .white, middleStroke: .wbOrangeOnNight, bottomStroke: .white)
                .frame(width: 132, height: 132)
                .scaleEffect(28.0 / 132.0)
                .frame(width: 28, height: 28)
            Text(ShareLayout.miniDate(wristband.date))
                .wbType(.stubMonth)
            Text(wristband.eventName)
                .wbType(.shareName)
                .textCase(.uppercase)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if let score = wristband.score {
                DashedDivider()
                    .stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(height: 1.5)
                Text("\(Text("\(score)").font(.wbShareMiniScore))\(Text(" /10").font(.wbShareMiniSuffix))")
            }
        }
        .foregroundStyle(Color.white)
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .frame(width: 108)
        .overlay {
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .strokeBorder(Color.white, lineWidth: 1.5)
        }
        .wbStickerKeyline()
    }
}

/// One horizontal line through the middle of its rect (stroke it dashed).
private struct DashedDivider: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

// MARK: - Previews

private let previewDate = Calendar(identifier: .gregorian)
    .date(from: DateComponents(year: 2026, month: 11, day: 7))!
private let previewBand = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: previewDate, score: 9, serial: 24)
private let previewLongBand = Wristband(
    eventName: "An Incredibly Long Event Name That Wraps", venueName: "The Incredible Very Long Venue Name Hall",
    date: previewDate, score: 10, serial: nil)

#Preview("Canvas · all layouts") {
    HStack(spacing: Spacing.sm) {
        ForEach(ShareLayout.allCases) { layout in
            ShareCanvasView(layout: layout, wristband: previewBand)
                .background(ShareCheckerboard())
        }
    }
    .padding(Spacing.sm)
    .background(Color.wbNight)
}

#Preview("Canvas · long name") {
    HStack(spacing: Spacing.sm) {
        ForEach(ShareLayout.allCases) { layout in
            ShareCanvasView(layout: layout, wristband: previewLongBand)
                .background(ShareCheckerboard())
        }
    }
    .padding(Spacing.sm)
    .background(Color.wbNight)
}

#Preview("Canvas · AX5 (export stays locked)") {
    ShareCanvasView(layout: .score, wristband: previewBand)
        .background(ShareCheckerboard())
        .environment(\.dynamicTypeSize, .accessibility5)
        .padding(Spacing.sm)
        .background(Color.wbNight)
}
