//
//  SearchHitRow.swift
//  wristband
//
//  One typeahead row (design/v7/search/V7SearchType.dc.html "hits"): a 44 pt thumbnail, the title with the
//  matched part in ExtraBold, and a meta line. 60 pt tall, growing with Dynamic Type.
//

import SwiftUI

struct SearchHitRow: View {

    let hit: SearchHit
    let query: String
    var showsSeparator = true
    let onPick: (SearchHit) -> Void

    @ScaledMetric(relativeTo: .body) private var thumbnailSide: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // V7SearchType hit row: min-height 60.
    static let minHeight: CGFloat = 60

    var body: some View {
        Button { onPick(hit) } label: {
            HStack(spacing: Spacing.sm) {
                thumbnail
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .wbType(.introBody)
                        .foregroundStyle(Color.wbInk)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    if !hit.meta.isEmpty {
                        Text(hit.meta)
                            .wbType(.caption)
                            .foregroundStyle(Color.wbSecondary)
                            .lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: Self.minHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { if showsSeparator { Color.wbHairline.frame(height: 1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hit.accessibilityLabel())
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
    }

    /// The plain runs inherit the row's type; the matched runs are set in ExtraBold.
    private var title: AttributedString {
        var result = AttributedString()
        for segment in SearchHighlight.segments(of: hit.title, matching: query) {
            var run = AttributedString(segment.text)
            if segment.isMatch { run.font = WBType.tileDay.font }
            result += run
        }
        return result
    }

    private var hint: String {
        switch hit.kind {
        case .artist: "Shows their dates"
        case .show: "Shows it on the map"
        case .venue: "Moves the map there"
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        switch hit.kind {
        case .artist:
            AvatarView(
                url: hit.imageURL, initial: hit.title.first.map { String($0) } ?? "?",
                seed: hit.entityID ?? hit.artistID ?? UUID(),
                diameter: thumbnailSide, type: .avatarMedium
            )
        case .show:
            VStack(spacing: 0) {
                if let day = hit.day {
                    Text(day.monthAbbreviation()).wbType(.tileMonth).foregroundStyle(Color.wbOrangeText)
                    Text(day.dayText).wbType(.tileDay).foregroundStyle(Color.wbInk)
                }
            }
            .frame(width: thumbnailSide, height: thumbnailSide)
            .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Color.wbPaper))
            .overlay(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).strokeBorder(Color.wbHairline, lineWidth: 1))
        case .venue:
            Image(systemName: "mappin")
                .foregroundStyle(Color.wbSecondary)
                .frame(width: thumbnailSide, height: thumbnailSide)
                .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Color.wbFill))
        }
    }
}

#if DEBUG
#Preview("SearchHitRow · artist, show, venue") {
    VStack(spacing: 0) {
        ForEach(SearchFixtures.hits) { SearchHitRow(hit: $0, query: "dan", onPick: { _ in }) }
    }
    .padding(.horizontal, Spacing.md)
}

#Preview("SearchHitRow · long title") {
    SearchHitRow(
        hit: SearchHit(id: "artist:1", kind: .artist, title: "Dan Deacon and the Extraordinarily Long Named Ensemble", meta: "Artist"),
        query: "dan", onPick: { _ in }
    )
    .padding(.horizontal, Spacing.md)
}

#Preview("SearchHitRow · AX5") {
    VStack(spacing: 0) {
        ForEach(SearchFixtures.hits) { SearchHitRow(hit: $0, query: "dan", onPick: { _ in }) }
    }
    .padding(.horizontal, Spacing.md)
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("SearchHitRow · AX3") {
    VStack(spacing: 0) {
        ForEach(SearchFixtures.hits) { SearchHitRow(hit: $0, query: "dan", onPick: { _ in }) }
    }
    .padding(.horizontal, Spacing.md)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
