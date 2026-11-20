//
//  ProfileStatBand.swift
//  wristband
//
//  Four-cell hairline stat band: shows, artists, average, venues (V4Profile lines 34-40).
//  Accessibility sizes switch to a 2x2 grid so nothing truncates.
//

import SwiftUI

struct ProfileStatBand: View {

    let stats: ProfileStats

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Cell: Identifiable {
        let value: String
        let label: String
        let spoken: String
        var id: String { label }
    }

    private var cells: [Cell] {
        [
            Cell(value: "\(stats.shows)", label: "shows", spoken: "\(stats.shows) \(stats.shows == 1 ? "show" : "shows")"),
            Cell(value: "\(stats.artists)", label: "artists", spoken: "\(stats.artists) \(stats.artists == 1 ? "artist" : "artists")"),
            Cell(value: stats.averageText, label: "average",
                 spoken: stats.averageText == "–" ? "No average yet" : "Average score \(stats.averageText)"),
            Cell(value: "\(stats.venues)", label: "venues", spoken: "\(stats.venues) \(stats.venues == 1 ? "venue" : "venues")"),
        ]
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        cell(cells[0], showsDivider: false).padding(.vertical, Spacing.xs)
                        cell(cells[1], showsDivider: true).padding(.vertical, Spacing.xs)
                    }
                    Divider().overlay(Color.wbHairline)
                    GridRow {
                        cell(cells[2], showsDivider: false).padding(.vertical, Spacing.xs)
                        cell(cells[3], showsDivider: true).padding(.vertical, Spacing.xs)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.element.id) { index, item in
                        cell(item, showsDivider: index > 0)
                    }
                }
            }
        }
        .padding(.vertical, 14) // V4Profile line 34: padding 14px 0
        .overlay(alignment: .top) { hairline }
        .overlay(alignment: .bottom) { hairline }
    }

    private var hairline: some View {
        Rectangle().fill(Color.wbHairline).frame(height: 1)
    }

    private func cell(_ item: Cell, showsDivider: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.value)
                .wbType(.statValue)
                .foregroundStyle(Color.wbInk)
            Text(item.label)
                .wbType(.statLabel)
                .foregroundStyle(Color.wbSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, showsDivider ? 14 : 0) // V4Profile: cells 2-4 padding-left 14px
        .overlay(alignment: .leading) {
            if showsDivider { Rectangle().fill(Color.wbHairline).frame(width: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.spoken)
    }
}

#Preview("ProfileStatBand") {
    ProfileStatBand(stats: ProfileInsights.stats(ProfileFixtures.wristbands()))
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("ProfileStatBand · empty") {
    ProfileStatBand(stats: ProfileInsights.stats([]))
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("ProfileStatBand · AX5") {
    ProfileStatBand(stats: ProfileInsights.stats(ProfileFixtures.wristbands()))
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
