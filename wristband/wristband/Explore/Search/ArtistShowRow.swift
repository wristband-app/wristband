//
//  ArtistShowRow.swift
//  wristband
//
//  One date in an artist's results (design/v7/search/V7SearchResults.dc.html, `shows`): a 48x56 date stub, the city,
//  "Venue · Thu", an orange friends line, then a score ring (logged) or an "I was there" pill (past, not logged).
//  The whole row is one VoiceOver element; the pill is its custom action.
//

import SwiftUI

struct ArtistShowRow: View {

    let show: ArtistShow
    let isOpening: Bool
    let onOpen: () -> Void
    let onLog: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static let minimumHeight: CGFloat = 76
    static let stubSize = CGSize(width: 48, height: 56)
    private var showsPill: Bool { show.isPast && !show.isLogged && !isOpening }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Button(action: onOpen) {
                HStack(spacing: Spacing.sm) {
                    ShowDateStub(day: show.day)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(show.title).wbType(.headline).foregroundStyle(Color.wbInk)
                        Text(show.meta()).wbType(.profileHandle).foregroundStyle(Color.wbSecondary).lineLimit(2)
                        if let friends = show.friendsText {
                            Text(friends).wbType(.meta).foregroundStyle(Color.wbOrangeText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if isOpening {
                        ProgressView()
                    } else if show.isLogged {
                        ScoreRing(score: show.myScore)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showsPill {
                Button(action: onLog) { Label("I was there", systemImage: "plus") }
                    .buttonStyle(WBPillButtonStyle(.fill))
            }
        }
        .frame(minHeight: Self.minimumHeight)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(show.accessibilityLabel())
        .accessibilityHint("Opens the show")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
        .accessibilityActions { if showsPill { Button("I was there", action: onLog) } }
    }
}

// MARK: - ShowDateStub

private struct ShowDateStub: View {

    let day: ShowDay
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = ArtistShowRow.stubSize.width
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = ArtistShowRow.stubSize.height

    var body: some View {
        VStack(spacing: 1) {
            Text(day.monthAbbreviation()).wbType(.overline).foregroundStyle(Color.wbOrangeText)
            Text(day.dayText).wbType(.stubDay).foregroundStyle(Color.wbInk)
        }
        .frame(width: width, height: height)
        .background(Color.wbPaper, in: RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).strokeBorder(Color.wbHairline, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

// MARK: - ScoreRing

private struct ScoreRing: View {

    let score: Int?
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 40

    var body: some View {
        Group {
            if let score {
                Text("\(score)").wbType(.rowTitle).foregroundStyle(Color.wbOrangeText)
            } else {
                Image(systemName: "checkmark").wbType(.rowTitle).foregroundStyle(Color.wbOrangeText)
            }
        }
        .frame(width: diameter, height: diameter)
        .overlay(Circle().strokeBorder(Color.wbOrange, lineWidth: 2))
        .accessibilityHidden(true)
    }
}

// MARK: - Skeleton

/// A placeholder row while the dates load.
struct ArtistShowRowSkeleton: View {

    private static let titleBarWidth: CGFloat = 128
    private static let metaBarWidth: CGFloat = 192
    private static let barHeight: CGFloat = 12

    var body: some View {
        HStack(spacing: Spacing.sm) {
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Color.wbFill)
                .frame(width: ArtistShowRow.stubSize.width, height: ArtistShowRow.stubSize.height)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Capsule().fill(Color.wbFill).frame(width: Self.titleBarWidth, height: Self.barHeight)
                Capsule().fill(Color.wbFill).frame(width: Self.metaBarWidth, height: Self.barHeight)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: ArtistShowRow.minimumHeight)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Rows") {
    let shows = SearchFixtures.danielCaesarShows
    VStack(spacing: 0) {
        ArtistShowRow(show: shows[1], isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: shows[3], isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: shows[0], isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: shows[2], isOpening: true, onOpen: {}, onLog: {})
        ArtistShowRowSkeleton()
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.wbPaper)
}

#Preview("Rows · AX5") {
    VStack(spacing: 0) {
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[1], isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[0], isOpening: false, onOpen: {}, onLog: {})
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Rows · AX3") {
    VStack(spacing: 0) {
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[1], isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[0], isOpening: false, onOpen: {}, onLog: {})
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
