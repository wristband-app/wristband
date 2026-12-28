//
//  ShowTile.swift
//  wristband
//
//  A square of a show's colour and pattern with the date in a white disc. With a photo, the photo
//  fills the square and the date moves to a corner disc in the show's colour.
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
        if let image {
            image.resizable().scaledToFill()
                .frame(width: shown, height: shown, alignment: .top) // faces sit high in a portrait
                .overlay(alignment: .bottomTrailing) {
                    date(diameter: shown * 0.48, fill: style.color).padding(shown * 0.05)
                }
        } else {
            date(diameter: shown * (base > 60 ? 0.57 : 0.72), fill: .white)
                .frame(width: shown, height: shown)
                .background(BandPattern(pattern: style.pattern, scale: base > 60 ? 1.7 : 1))
                .background(style.color)
        }
    }

    private func date(diameter: CGFloat, fill: Color) -> some View {
        VStack(spacing: 0) {
            Text(month).wbType(.stubMonth)
            Text(day).wbType(.stubDay)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(Color.wbInk)
        .padding(Spacing.xxs)
        .frame(width: diameter, height: diameter)
        .background(fill, in: .circle)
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
