//
//  CommonShowRow.swift
//  wristband
//
//  One "You were both there" row (design/v8/Friend.dc.html): ring, name over "Venue · Year", and both
//  scores under the You / name columns. One button. Stacks at accessibility sizes.
//

import SwiftUI

/// The You / Maya labels over the score columns. The rows say the same to VoiceOver.
struct CommonShowColumns: View {
    let friendFirstName: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: 0) {
                Spacer()
                ForEach(["You", friendFirstName], id: \.self) { name in
                    Text(name).lineLimit(1).minimumScaleFactor(0.7).frame(width: CommonShowRow.scoreColumn)
                }
            }
            .wbType(.meta)
            .foregroundStyle(Color.wbSecondary)
            .accessibilityHidden(true)
        }
    }
}

struct CommonShowRow: View {

    static let scoreColumn: CGFloat = 52


    let show: CommonShow
    let friendFirstName: String
    let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var event: Event { show.event }

    var body: some View {
        Button(action: onTap) {
            layout
                .padding(.vertical, Spacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens the show")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var layout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ring
                titleAndMeta(lineLimit: nil)
                scoreLine("You", show.myScore)
                scoreLine(friendFirstName, show.theirScore)
            }
        } else {
            HStack(spacing: 0) {
                ring
                titleAndMeta(lineLimit: 1).padding(.leading, Spacing.sm)
                Spacer(minLength: Spacing.xs)
                ForEach(Array([show.myScore, show.theirScore].enumerated()), id: \.offset) { _, score in
                    digits(score).frame(width: Self.scoreColumn)
                }
            }
        }
    }

    private var ring: some View {
        WristbandThumbnail(style: BandStyle(eventID: event.id), size: 50)
    }

    private func digits(_ score: Int?) -> some View {
        Text(score.map(String.init) ?? "–").wbType(.rowScore).foregroundStyle(Color.wbInk)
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

    private func scoreLine(_ label: String, _ score: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            digits(score)
            Text(label).wbType(.meta).foregroundStyle(Color.wbSecondary)
        }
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
