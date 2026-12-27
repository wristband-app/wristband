//
//  ProfileStatBand.swift
//  wristband
//
//  Hairline stat band (four cells on Profile, three on Friend profile): shows, artists, average, venues (V4Profile lines 34-40).
//  Accessibility sizes switch to a 2x2 grid so nothing truncates.
//

import SwiftUI

struct ProfileStatBand: View {

    /// One cell. `isHighlighted` draws the value in orange (Friend profile "in common").
    struct Cell: Identifiable {
        let value: String
        let label: String
        let spoken: String
        var isHighlighted = false
        var actionHint: String? = nil
        var onTap: (() -> Void)? = nil
        var id: String { label }
    }

    let cells: [Cell]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(stats: ProfileStats, onTapArtists: (() -> Void)? = nil) {
        cells = Self.cells(for: stats, onTapArtists: onTapArtists)
    }

    init(cells: [Cell]) {
        self.cells = cells
    }

    static func cells(for stats: ProfileStats, onTapArtists: (() -> Void)? = nil) -> [Cell] {
        [
            Cell(value: "\(stats.shows)", label: "shows", spoken: "\(stats.shows) \(stats.shows == 1 ? "show" : "shows")"),
            Cell(value: "\(stats.artists)", label: "artists",
                 spoken: "\(stats.artists) \(stats.artists == 1 ? "artist" : "artists")",
                 actionHint: onTapArtists == nil ? nil : "Opens followed artists",
                 onTap: onTapArtists),
            Cell(value: stats.averageText, label: "average",
                 spoken: stats.averageText == "–" ? "No average yet" : "Average score \(stats.averageText)"),
            Cell(value: "\(stats.venues)", label: "venues", spoken: "\(stats.venues) \(stats.venues == 1 ? "venue" : "venues")"),
        ]
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Rows of two: 4 cells make a 2x2 grid, 3 cells make 2 + 1.
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    ForEach(Array(cells.chunked(into: 2).enumerated()), id: \.offset) { index, row in
                        if index > 0 { Divider().overlay(Color.wbHairline) }
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.element.id) { column, item in
                                cell(item, showsDivider: column > 0).padding(.vertical, Spacing.xs)
                            }
                        }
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

    @ViewBuilder
    private func cell(_ item: Cell, showsDivider: Bool) -> some View {
        let body = VStack(alignment: .leading, spacing: 0) {
            Text(item.value)
                .wbType(.statValue)
                .foregroundStyle(item.isHighlighted ? Color.wbOrange : Color.wbInk)
            Text(item.label)
                .wbType(.statLabel)
                .foregroundStyle(Color.wbSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget, alignment: .leading)
        .padding(.leading, showsDivider ? 14 : 0) // V4Profile: cells 2-4 padding-left 14px
        .contentShape(Rectangle())
        .overlay(alignment: .leading) {
            if showsDivider { Rectangle().fill(Color.wbHairline).frame(width: 1) }
        }

        if let onTap = item.onTap {
            Button(action: onTap) { body }
                .buttonStyle(.plain)
                .accessibilityLabel(item.spoken)
                .accessibilityHint(item.actionHint ?? "")
        } else {
            body
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.spoken)
        }
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0 ..< Swift.min($0 + size, count)]) }
    }
}

#if DEBUG
// Previews use DEBUG-only fixtures, so they compile out of Release.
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

#Preview("ProfileStatBand · Friend · 3 cells") {
    ProfileStatBand(cells: [
        .init(value: "41", label: "shows", spoken: "41 shows"),
        .init(value: "8.1", label: "average", spoken: "Average score 8.1"),
        .init(value: "4", label: "in common", spoken: "4 shows in common", isHighlighted: true),
    ])
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}
#endif
