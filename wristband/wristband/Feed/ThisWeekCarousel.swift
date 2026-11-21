//
//  ThisWeekCarousel.swift
//  wristband
//
//  "This week" section of the Feed (V4Home lines 30-52): a title row and a horizontal row of
//  poster cards that bleed to the screen edge. The "Maya + 2 going" line is left out (no data).
//

import SwiftUI

struct ThisWeekCarousel: View {

    let title: String
    let events: [Event]
    let onSelect: (Event) -> Void
    let onSeeAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) { // V4Home line 34: margin-top 12px
            ViewThatFits(in: .horizontal) {
                titleRow(stacked: false)
                titleRow(stacked: true)
            }
            .padding(.horizontal, Spacing.lg)

            ScrollView(.horizontal) {
                LazyHStack(spacing: Self.cardGap) {
                    ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                        ThisWeekCard(event: event, glowIndex: index) { onSelect(event) }
                    }
                }
            }
            .contentMargins(.horizontal, Spacing.lg, for: .scrollContent) // V4Home line 34: padding 0 20px
            .scrollIndicators(.hidden)
        }
    }

    private static let cardGap: CGFloat = 10 // V4Home line 34: gap 10px

    private func titleRow(stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            Text(title)
                .wbType(.title)
                .lineLimit(2)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            if !stacked { Spacer(minLength: 0) }
            Button(action: onSeeAll) {
                Text("See all")
                    .font(.wbPillLabel)
                    .foregroundStyle(Color.wbOrangeText)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("See all shows")
        }
    }
}

// MARK: - Card

private struct ThisWeekCard: View {

    let event: Event
    let glowIndex: Int
    let action: () -> Void

    // V4Home line 35: flex 0 0 148px, height 196px; scrim 140px; chip 26px high at 10px.
    @ScaledMetric(relativeTo: .headline) private var width: CGFloat = 148
    private static let minHeight: CGFloat = 196
    private static let scrimHeight: CGFloat = 140
    private static let chipHeight: CGFloat = 26
    private static let chipInset: CGFloat = 10
    private static let chipPadding: CGFloat = 9   // V4Home line 38: padding 0 9px
    private static let chipGap: CGFloat = 5       // V4Home line 38: gap 5px
    private static let chipRadius: CGFloat = 8    // V4Home line 38: radius 8px
    /// A scaled card never takes more than this share of the visible width, so the next card peeks in.
    private static let maxWidthShare: CGFloat = 0.8
    // V4Home lines 35/41/47: the gradient centre differs per card.
    private static let glowCenters = [UnitPoint(x: 0.28, y: 0.24), UnitPoint(x: 0.55, y: 0.10), UnitPoint(x: 0.80, y: 0.30)]

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                chip
                Spacer(minLength: Spacing.md)
                Text(event.name)
                    .wbType(.posterTitle)
                    .lineLimit(3)
                Text(event.venueName)
                    .wbType(.heroVenue)
                    .padding(.top, Spacing.xxs / 2)
            }
            .foregroundStyle(Color.wbPaper)
            .padding(Spacing.sm)
            .containerRelativeFrame(.horizontal, alignment: .leading) { length, _ in min(width, length * Self.maxWidthShare) }
            .frame(minHeight: Self.minHeight)
            .background { poster }
            .clipShape(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous))
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel("\(event.name), \(event.venueName), \(event.startsAt.formatted(.dateTime.weekday(.wide).month(.wide).day()))")
        .accessibilityHint("Opens the show")
    }

    private var chip: some View {
        HStack(spacing: Self.chipGap) {
            Text(event.startsAt.formatted(.dateTime.weekday(.abbreviated)))
                .wbType(.posterChipDay)
                .textCase(.uppercase)
            Text(event.startsAt.formatted(.dateTime.day()))
                .wbType(.posterChipDate)
        }
        .foregroundStyle(Color.wbInk)
        .padding(.horizontal, Self.chipPadding)
        .frame(minHeight: Self.chipHeight)
        .background(RoundedRectangle(cornerRadius: Self.chipRadius, style: .continuous).fill(Color.wbPaper))
        .padding([.leading, .top], Self.chipInset - Spacing.sm) // sits 10pt from the card edge inside the 12pt padding
    }

    private var poster: some View {
        ZStack(alignment: .bottom) {
            EllipticalGradient(
                stops: [
                    .init(color: .wbPosterGlow, location: 0),
                    .init(color: .wbPosterMid, location: 0.55),
                    .init(color: .wbInk, location: 1),
                ],
                center: Self.glowCenters[glowIndex % Self.glowCenters.count],
                startRadiusFraction: 0,
                endRadiusFraction: 1
            )
            LinearGradient(colors: [Color.wbNight.opacity(0), Color.wbNight.opacity(0.68)], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.scrimHeight) // V4Home line 36: 140px, rgba(14,14,17,0.68)
        }
    }
}

#if DEBUG
// Previews use DEBUG-only fixtures, so they compile out of Release.
#Preview("ThisWeekCarousel") {
    ThisWeekCarousel(title: "This week in Edmonton", events: FeedFixtures.thisWeek(), onSelect: { _ in }, onSeeAll: {})
        .padding(.vertical, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("ThisWeekCarousel · AX5") {
    ThisWeekCarousel(title: "This week in Edmonton", events: FeedFixtures.thisWeek(), onSelect: { _ in }, onSeeAll: {})
        .padding(.vertical, Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
