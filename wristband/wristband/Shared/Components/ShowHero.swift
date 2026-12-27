//
//  ShowHero.swift
//  wristband
//
//  The full-width header of a show: its pattern (or a photo of the artist) over its colour,
//  with the name in the title face. Design: design/v8/Event.dc.html and Artist.dc.html.
//  Place it at the top of a ScrollView that ignores the top safe area.
//

import SwiftUI

struct ShowHero: View {

    static let artHeight: CGFloat = 204

    let style: BandStyle
    let title: String
    /// Date, venue, or "You've seen them twice".
    let detail: String
    /// The tour, above the title.
    var overline: String? = nil
    var photo: UIImage? = nil

    @State private var hasSettled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            art
            VStack(alignment: .leading, spacing: 6) {
                if let overline {
                    Text(overline)
                        .wbType(.overline)
                        .textCase(.uppercase)
                        .accessibilityLabel(overline) // spoken in normal case, not as shouted caps
                }
                Text(title)
                    .wbType(.display)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text(detail)
                    .wbType(.importTitle)
            }
            .foregroundStyle(Color.wbInk)
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(style.color)
    }

    private var art: some View {
        ZStack {
            // The pattern opens up from slightly larger, like a poster coming into focus.
            BandPattern(pattern: style.pattern, scale: 2.4)
                .wbMotionScale(hasSettled ? 1 : 1.12, anchor: .bottomLeading)
                .wbAnimation(Motion.standard, value: hasSettled)
            if let photo {
                Color.clear
                    .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                    .clipped()
                    .transition(.opacity)
            }
        }
        .background(style.color)
        .frame(height: Self.artHeight)
        .clipped()
        // Pulling down past the top stretches the art instead of showing a gap.
        .visualEffect { content, proxy in
            let pull = max(0, proxy.frame(in: .scrollView).minY)
            return content.scaleEffect(1 + pull / proxy.size.height, anchor: .bottom)
        }
        .wbAnimation(Motion.standard, value: photo != nil)
        .onAppear { hasSettled = true }
        .accessibilityHidden(true)
    }
}

#Preview("Show hero") {
    ScrollView {
        ShowHero(style: BandStyle(hue: .pink, pattern: .stripes), title: "Night Fever",
                 detail: "Sat, Nov 7, 2026 · 7:00 PM\nRogers Place, Edmonton", overline: "The Long Way Tour")
    }
    .ignoresSafeArea(edges: .top)
}

#Preview("Show hero · AX5") {
    ScrollView {
        ShowHero(style: BandStyle(hue: .blue, pattern: .dots), title: "Harbor Lights", detail: "You've seen them twice")
    }
    .ignoresSafeArea(edges: .top)
    .environment(\.dynamicTypeSize, .accessibility5)
}
