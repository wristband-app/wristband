//
//  ShowTile.swift
//  wristband
//
//  A square of a show's colour and pattern with the date in a white disc.
//  Design: design/v8/Explore.dc.html (92pt list tile). The surrounding row speaks for it.
//

import SwiftUI

struct ShowTile: View {

    let style: BandStyle
    /// "NOV"
    let month: String
    /// "27"
    let day: String
    private let base: CGFloat
    @ScaledMetric private var side: CGFloat

    init(style: BandStyle, month: String, day: String, side: CGFloat = 92) {
        self.style = style
        self.month = month
        self.day = day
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
        VStack(spacing: 0) {
            Text(month).wbType(.stubMonth)
            Text(day).wbType(.stubDay)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(Color.wbInk)
        .padding(Spacing.xxs)
        .frame(width: shown * (base > 60 ? 0.57 : 0.72), height: shown * (base > 60 ? 0.57 : 0.72))
        .background(Color.white, in: .circle)
        .frame(width: shown, height: shown)
        .background(BandPattern(pattern: style.pattern, scale: base > 60 ? 1.7 : 1))
        .background(style.color)
        .clipShape(.rect(cornerRadius: shown * 0.26, style: .continuous))
        .accessibilityHidden(true)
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
