//
//  LineupRowView.swift
//  wristband
//
//  One ranked row (V4Lineup.dc.html): rank, filled DateTile, name over "Venue · Year", score.
//  The whole row is one button. At accessibility sizes it stacks so nothing truncates.
//

import SwiftUI

struct LineupRowView: View {

    let row: LineupRow
    let year: Int
    let spokenLabel: String
    let zoomNamespace: Namespace.ID
    let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var event: Event { row.item.event }

    var body: some View {
        Button(action: onTap) {
            layout
                .padding(.top, Spacing.xs) // V4Lineup: row padding-top 8
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens wristband details")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var layout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.sm) {
                    rank
                    tile
                    Spacer(minLength: Spacing.xs)
                    score
                }
                titleAndMeta(lineLimit: nil)
            }
            .padding(.bottom, Spacing.sm)
            .overlay(alignment: .bottom) { hairline }
        } else {
            HStack(alignment: .center, spacing: 10) { // V4Lineup: row gap 10
                rank
                HStack(spacing: Spacing.sm) {
                    tile
                    titleAndMeta(lineLimit: 1)
                    Spacer(minLength: 0)
                    score
                }
                .padding(.top, Spacing.xxs)
                .padding(.bottom, Spacing.sm)
                .overlay(alignment: .bottom) { hairline }
            }
        }
    }

    private var rank: some View {
        Text("\(row.rank)")
            .wbType(.groupTitle)
            .foregroundStyle(row.isTopThree ? Color.wbInk : Color.wbSecondary)
            .monospacedDigit()
            .frame(minWidth: 26, alignment: .leading) // V4Lineup: rank column 26
    }

    private var tile: some View {
        DateTile(
            month: WristbandView.stubMonth(from: event.startsAt),
            day: WristbandView.stubDay(from: event.startsAt),
            filled: true
        )
        .matchedTransitionSource(id: row.id, in: zoomNamespace)
    }

    private func titleAndMeta(lineLimit: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(event.name)
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .lineLimit(lineLimit.map { $0 + 1 }) // long names get a second line
            Text("\(event.venueName) · \(String(year))")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .lineLimit(lineLimit)
        }
    }

    private var score: some View {
        Text(row.item.score.map(String.init) ?? "–")
            .wbType(.statValue)
            .foregroundStyle(Color.wbInk)
            .monospacedDigit()
            .frame(minWidth: 30, alignment: .trailing) // V4Lineup: score min-width 30
    }

    private var hairline: some View {
        Rectangle().fill(Color.wbHairline).frame(height: 1)
    }
}

#if DEBUG
private struct RowPreview: View {
    var index = 0
    var rank = 1
    var name: String?
    @Namespace private var namespace

    var body: some View {
        let base = ProfileFixtures.wristbands()[index]
        let item = name.map {
            ProfileWristband(id: base.id, score: base.score, serial: base.serial,
                             event: Event(id: base.event.id, name: $0, venueName: base.event.venueName,
                                          venueCity: base.event.venueCity, startsAt: base.event.startsAt,
                                          year: base.event.year, source: base.event.source, sourceId: base.event.sourceId))
        } ?? base
        let row = LineupRow(rank: rank, item: item)
        LineupRowView(row: row, year: 2026, spokenLabel: Lineup.spokenLabel(row, calendar: .current),
                      zoomNamespace: namespace, onTap: {})
            .padding(.horizontal, Spacing.lg)
            .background(Color.wbPaper)
    }
}

#Preview("Row · top three") { RowPreview() }
#Preview("Row · rank 4+") { RowPreview(index: 5, rank: 4) }
#Preview("Row · long name") { RowPreview(name: "Harbor Lights Music & Arts Festival with Very Long Name") }
#Preview("Row · AX5") { RowPreview().environment(\.dynamicTypeSize, .accessibility5) }
#endif
