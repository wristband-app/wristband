//
//  CommonShowRow.swift
//  wristband
//
//  One "You were both there" row (V4Friend lines 24-26): filled DateTile, name over
//  "Venue · Year", and both scores. One button. Stacks at accessibility sizes.
//

import SwiftUI

struct CommonShowRow: View {

    let show: CommonShow
    let friendFirstName: String
    let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var event: Event { show.event }

    /// Keeps a long first name from squeezing the title at default sizes.
    private static let maxScoreColumnWidth: CGFloat = 120

    var body: some View {
        Button(action: onTap) {
            layout
                .padding(.vertical, 10) // V4Friend line 25: padding 10px 0
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens the show")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var layout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.sm) {
                    tile
                    Spacer(minLength: Spacing.xs)
                    scores(lineLimit: nil)
                }
                titleAndMeta(lineLimit: nil)
            }
        } else {
            HStack(spacing: Spacing.sm) { // V4Friend line 25: gap 12px
                tile
                titleAndMeta(lineLimit: 1)
                Spacer(minLength: 0)
                scores(lineLimit: 1)
                    .frame(maxWidth: Self.maxScoreColumnWidth, alignment: .trailing)
            }
        }
    }

    private var tile: some View {
        DateTile(
            month: WristbandView.stubMonth(from: event.startsAt),
            day: WristbandView.stubDay(from: event.startsAt),
            filled: true
        )
    }

    private func titleAndMeta(lineLimit: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(event.name)
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .lineLimit(lineLimit)
            Text("\(event.venueName) · \(String(event.year))")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .lineLimit(lineLimit)
        }
    }

    private func scores(lineLimit: Int?) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            scoreLine(friendFirstName, show.theirScore, lineLimit: lineLimit)
            scoreLine("You", show.myScore, lineLimit: lineLimit)
        }
    }

    private func scoreLine(_ label: String, _ score: Int?, lineLimit: Int?) -> some View {
        let name = Text(verbatim: "\(label) ").font(.wbMeta).foregroundStyle(Color.wbSecondary)
        let number = Text(score.map(String.init) ?? "–").font(.wbMetaStrong).foregroundStyle(Color.wbInk)
        return Text("\(name)\(number)").lineLimit(lineLimit)
    }

    private var spokenLabel: String {
        let date = event.startsAt.formatted(.dateTime.month(.wide).day().year())
        let theirs = show.theirScore.map { "\($0)" } ?? "unrated"
        let mine = show.myScore.map { "\($0)" } ?? "unrated"
        return "\(event.name), \(event.venueName), \(date). \(friendFirstName) scored \(theirs), you scored \(mine)."
    }
}

#if DEBUG
private enum CommonShowRowPreviewData {
    static var show: CommonShow {
        let mine = ProfileFixtures.wristbands()
        let theirs = FriendFixtures.wristbands()
        return FriendInsights.common(mine: mine, theirs: theirs)[0]
    }
}

#Preview("CommonShowRow") {
    CommonShowRow(show: CommonShowRowPreviewData.show, friendFirstName: "Maya", onTap: {})
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("CommonShowRow · long first name") {
    CommonShowRow(show: CommonShowRowPreviewData.show, friendFirstName: "Maximiliana", onTap: {})
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("CommonShowRow · AX5") {
    CommonShowRow(show: CommonShowRowPreviewData.show, friendFirstName: "Maya", onTap: {})
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
