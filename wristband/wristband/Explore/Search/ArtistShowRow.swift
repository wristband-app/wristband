//
//  ArtistShowRow.swift
//  wristband
//
//  One date in an artist's results (design/v7/search/V7SearchResults.dc.html, `shows`): a 48x56 date stub, the city,
//  the artist with their tour or festival, "Venue · Thu", an orange friends line, then a score ring (logged) or an "I was there" pill (past, not logged).
//  The whole row is one VoiceOver element; the pill is its custom action.
//

import SwiftUI

struct ArtistShowRow: View {

    let show: ArtistShow
    let artistName: String
    let isOpening: Bool
    let onOpen: () -> Void
    let onLog: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static let minimumHeight: CGFloat = 76
    static let stubSize = CGSize(width: 56, height: 56)
    private var showsPill: Bool { show.isPast && !show.isLogged && !isOpening }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Button(action: onOpen) {
                if show.isLogged, !isOpening {
                    // One of your nights with them.
                    WristbandView(
                        wristband: Wristband(eventName: show.title, venueName: show.venueName, date: show.startsAt,
                                             score: show.myScore, serial: nil, eventID: show.id),
                        size: .row, variant: .yours
                    )
                    .padding(.vertical, Spacing.xxs)
                } else {
                    row
                }
            }
            .buttonStyle(.plain)
            if showsPill {
                Button(action: onLog) { Text("I was there") }
                    .buttonStyle(WBPillButtonStyle(.fill))
            }
        }
        .frame(minHeight: Self.minimumHeight)
        .overlay(alignment: .bottom) { if !show.isLogged { Rectangle().fill(Color.wbHairline).frame(height: 1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(show.accessibilityLabel(artist: artistName))
        .accessibilityHint("Opens the show")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
        .accessibilityActions { if showsPill { Button("I was there", action: onLog) } }
    }

    private var row: some View {
        HStack(spacing: Spacing.sm) {
            ShowTile(style: BandStyle(eventID: show.id), month: show.day.monthAbbreviation(), day: show.day.dayText, side: 56)
            VStack(alignment: .leading, spacing: 0) {
                Text(show.title).wbType(.headline).foregroundStyle(Color.wbInk)
                Text(show.billing(artist: artistName)).wbType(.detailNames).foregroundStyle(Color.wbInkMuted)
                Text(show.meta()).wbType(.profileHandle).foregroundStyle(Color.wbSecondary).lineLimit(2)
                if let friends = show.friendsText {
                    Text(friends).wbType(.controlLabel).foregroundStyle(Color.wbInk)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if isOpening { ProgressView() }
        }
        .padding(.vertical, Spacing.sm)
        .contentShape(Rectangle())
    }
}

/// A placeholder row while the dates load.
struct ArtistShowRowSkeleton: View {

    private static let titleBarWidth: CGFloat = 128
    private static let metaBarWidth: CGFloat = 192
    private static let barHeight: CGFloat = 12

    var body: some View {
        HStack(spacing: Spacing.sm) {
            RoundedRectangle(cornerRadius: Radius.poster, style: .continuous).fill(Color.wbFill)
                .frame(width: ArtistShowRow.stubSize.width, height: ArtistShowRow.stubSize.height)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Capsule().fill(Color.wbFill).frame(width: Self.titleBarWidth, height: Self.barHeight)
                Capsule().fill(Color.wbFill).frame(width: Self.metaBarWidth, height: Self.barHeight)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: ArtistShowRow.minimumHeight)
        .wbSkeletonPulse()
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Rows") {
    let shows = SearchFixtures.danielCaesarShows
    VStack(spacing: 0) {
        ArtistShowRow(show: shows[1], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: shows[3], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: shows[0], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: shows[2], artistName: "Daniel Caesar", isOpening: true, onOpen: {}, onLog: {})
        ArtistShowRowSkeleton()
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.wbPaper)
}

#Preview("Rows · AX5") {
    VStack(spacing: 0) {
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[1], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[0], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Rows · AX3") {
    VStack(spacing: 0) {
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[1], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
        ArtistShowRow(show: SearchFixtures.danielCaesarShows[0], artistName: "Daniel Caesar", isOpening: false, onOpen: {}, onLog: {})
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
