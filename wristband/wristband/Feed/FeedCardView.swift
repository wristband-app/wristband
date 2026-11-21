//
//  FeedCardView.swift
//  wristband
//
//  One friend's wristband in the Feed (V4Home lines 59-66): avatar row, the ink band, the
//  optional note and the "I was there too" pill. Likes and comments are not shown (no data).
//

import SwiftUI

struct FeedCardView: View {

    let item: FeedItem
    let now: Date
    let onOpenEvent: () -> Void
    let onOpenFriend: () -> Void
    let onIWasThere: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            header
            Button(action: onOpenEvent) {
                WristbandView(wristband: item.wristband, size: .row, variant: .friend(ownerFirstName: item.ownerFirstName))
            }
            .buttonStyle(.wbPress)
            .accessibilityHint("Opens the show")
            if let note = item.trimmedNote {
                Text(note)
                    .wbType(.body)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: onIWasThere) {
                Label("I was there too", systemImage: "plus")
            }
            .buttonStyle(WBPillButtonStyle(.fill))
            .accessibilityHint("Opens the Log sheet for \(item.event.name).")
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }

    private static let rowGap: CGFloat = 10 // V4Home line 59: gap 10px

    private var header: some View {
        Button(action: onOpenFriend) { headerContent }
            .buttonStyle(.wbPress)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(item.ownerName) was there, \(FeedTime.spokenLabel(for: item.createdAt, now: now, calendar: .current))")
            .accessibilityHint("Opens \(item.ownerName)'s profile")
            .accessibilityAddTraits(.isButton)
    }

    private var headerContent: some View {
        HStack(alignment: .top, spacing: Self.rowGap) {
            AvatarView(url: item.ownerAvatarURL, initial: item.initials, seed: item.ownerID, diameter: 36, type: .avatarSmall)
            (Text(item.ownerName).font(.wbFeedName).foregroundStyle(Color.wbInk)
                + Text(" was there").font(.wbFeedAction).foregroundStyle(Color.wbSecondary))
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            Text(FeedTime.label(for: item.createdAt, now: now, calendar: .current))
                .wbType(.statLabel)
                .foregroundStyle(Color.wbSecondary)
                .frame(minHeight: 36)
        }
        .contentShape(Rectangle())
    }
}

#if DEBUG
// Previews use DEBUG-only fixtures, so they compile out of Release.
#Preview("FeedCardView") {
    let now = Date()
    VStack(spacing: 0) {
        ForEach(FeedFixtures.items(now: now)) { item in
            FeedCardView(item: item, now: now, onOpenEvent: {}, onOpenFriend: {}, onIWasThere: {})
        }
    }
    .padding(.horizontal, Spacing.lg)
    .background(Color.wbPaper)
}
#endif
