//
//  ShowTile.swift
//  wristband
//
//  A show as a square. The large tile is the artist's photo, or the show's pattern behind a microphone
//  when there is no photo, over a strip in the show's colour with the date, so the date always sits in
//  the same place and never covers a face. The small tile has no photo: the date in a white disc.
//  Design: design/v8/Explore.dc.html (92pt list tile). The surrounding row speaks for it.
//

import SwiftUI

struct ShowTile: View {

    let style: BandStyle
    /// "NOV"
    let month: String
    /// "27"
    let day: String
    private var photo: URL?
    private var fallbackPhoto: URL?
    private let base: CGFloat
    @ScaledMetric private var side: CGFloat

    init(style: BandStyle, month: String, day: String, side: CGFloat = 92,
         photo: URL? = nil, fallbackPhoto: URL? = nil) {
        self.style = style
        self.month = month
        self.day = day
        self.photo = photo
        self.fallbackPhoto = fallbackPhoto
        base = side
        _side = ScaledMetric(wrappedValue: side, relativeTo: .body)
    }

    init(event: Event, side: CGFloat = 92) {
        self.init(style: BandStyle(eventID: event.id), month: WristbandView.stubMonth(from: event.startsAt),
                  day: WristbandView.stubDay(from: event.startsAt), side: side)
    }

    var body: some View {
        // A long list can't give half the screen to its tiles.
        let shown = min(side, base * 1.5)
        Group {
            if let photo {
                // The patterned tile holds the place while the photo loads, and stays if it can't.
                AsyncImage(url: photo) { phase in
                    if case .failure = phase, let fallbackPhoto {
                        AsyncImage(url: fallbackPhoto) { tile($0.image, shown: shown) }
                    } else {
                        tile(phase.image, shown: shown)
                    }
                }
            } else {
                tile(nil, shown: shown)
            }
        }
        .frame(width: shown, height: shown)
        .clipShape(.rect(cornerRadius: shown * 0.26, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func tile(_ image: Image?, shown: CGFloat) -> some View {
        if base <= 60 {
            date(diameter: shown * 0.72)
                .frame(width: shown, height: shown)
                .background(BandPattern(pattern: style.pattern))
                .background(style.color)
        } else {
            let strip = shown * 0.28
            VStack(spacing: 0) {
                Group {
                    if let image {
                        image.resizable().scaledToFill()
                            .frame(width: shown, height: shown - strip, alignment: .top) // faces sit high in a portrait
                    } else {
                        placeholder(diameter: shown * 0.44)
                            .frame(width: shown, height: shown - strip)
                            .background(BandPattern(pattern: style.pattern, scale: 1.7))
                            .background(style.color)
                    }
                }
                .clipped()
                Text("\(month) \(day)")
                    .wbType(.controlLabel)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, Spacing.xs)
                    .frame(width: shown, height: strip)
                    .background(style.color)
            }
        }
    }

    private func placeholder(diameter: CGFloat) -> some View {
        Image(systemName: "music.microphone")
            .resizable().scaledToFit()
            .foregroundStyle(Color.wbInk)
            .padding(diameter * 0.26)
            .frame(width: diameter, height: diameter)
            .background(.white, in: .circle)
    }

    private func date(diameter: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(month).wbType(.stubMonth)
            Text(day).wbType(.stubDay)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(Color.wbInk)
        .padding(Spacing.xxs)
        .frame(width: diameter, height: diameter)
        .background(.white, in: .circle)
    }
}

#Preview("Show tiles") {
    HStack {
        ShowTile(style: BandStyle(hue: .violet, pattern: .check), month: "NOV", day: "14")
        ShowTile(style: BandStyle(hue: .mint, pattern: .stripes), month: "NOV", day: "20", side: 56)
    }
    .padding(Spacing.lg)
}

#Preview("Show tiles · AX5") {
    ShowTile(style: BandStyle(hue: .violet, pattern: .check), month: "NOV", day: "14")
        .environment(\.dynamicTypeSize, .accessibility5)
}
