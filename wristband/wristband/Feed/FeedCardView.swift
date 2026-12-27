//
//  FeedCardView.swift
//  wristband
//
//  One community wristband in the Feed (V4Home lines 59-66): avatar row, the ink band, the
//  optional note, likes, one-level replies, and the "I was there too" pill.
//

import SwiftUI

struct FeedCardView: View {

    let item: FeedItem
    let now: Date
    let onOpenEvent: () -> Void
    let onOpenFriend: () -> Void
    let onIWasThere: () -> Void
    var social: WristbandSocialCounts = WristbandSocialCounts()
    var onLike: () -> Void = {}
    var onReplies: () -> Void = {}
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
            FeedPhotoStrip(photos: item.photos, loader: loader, onOpenEvent: onOpenEvent)
            let socialActions = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(spacing: Spacing.sm))
            socialActions {
                Button(action: onLike) {
                    Text(social.liked ? "Liked · \(social.likeCount)" : "Like · \(social.likeCount)")
                        .frame(minHeight: Spacing.touchTarget)
                }
                .buttonStyle(.wbTextInk)
                .accessibilityLabel(social.liked ? "Unlike, \(social.likeCount) likes" : "Like, \(social.likeCount) likes")
                Button(action: onReplies) {
                    Text(social.replyCount == 1 ? "1 reply" : "\(social.replyCount) replies")
                        .frame(minHeight: Spacing.touchTarget)
                }
                .buttonStyle(.wbTextInk)
                .accessibilityHint("Opens replies")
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
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Self.rowGap))
        return layout {
            AvatarView(url: item.ownerAvatarURL, initial: item.initials, seed: item.ownerID, diameter: 36, type: .avatarSmall)
            Text("\(Text(item.ownerName).font(.wbFeedName).foregroundStyle(Color.wbInk))\(Text(" was there").font(.wbFeedAction).foregroundStyle(Color.wbSecondary))")
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            Text(FeedTime.label(for: item.createdAt, now: now, calendar: .current))
                .wbType(.statLabel)
                .foregroundStyle(Color.wbSecondary)
                .frame(minHeight: 36)
        }
        .frame(minHeight: Spacing.touchTarget)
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

struct ArtistFeedCard: View {
    let post: ArtistPost
    let onOpenEvent: () -> Void
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Button(action: onOpenEvent) {
                details
            }
            .buttonStyle(.wbPress)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens the show")
            FeedPhotoStrip(photos: post.photos, loader: loader, onOpenEvent: onOpenEvent)
        }
        .padding(.vertical, Spacing.md)
        .overlay(alignment: .top) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }

    private var details: some View {
        let event = post.event
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.sm))
        return layout {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(event.artistName ?? event.name)
                    .wbType(.title)
                if let tour = event.tourName, !tour.isEmpty {
                    Text(tour).wbType(.headline)
                }
                Text(event.venueName).wbType(.body)
                Text(event.startsAt, format: .dateTime.month(.abbreviated).day().year())
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let average = post.average {
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: Spacing.xxs) {
                    Text(average, format: .number.precision(.fractionLength(1)))
                        .wbType(.statValue)
                        .monospacedDigit()
                    Text("Average")
                        .wbType(.statLabel)
                        .foregroundStyle(Color.wbSecondary)
                }
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color.wbInk)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }
}

private struct FeedPhotoStrip: View {
    let photos: [WristbandPhoto]
    let loader: any WristbandPhotoLoading
    let onOpenEvent: () -> Void

    var body: some View {
        if !photos.isEmpty {
            ScrollView(.horizontal) {
                LazyHStack(spacing: Spacing.xs) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        Button(action: onOpenEvent) {
                            WristbandPhotoTile(path: photo.path, loader: loader)
                                .containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: Spacing.xs)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                        .accessibilityHint("Opens the show")
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

#if DEBUG
private let samplePhotos = (0..<4).map {
    WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "sample-\($0)", position: $0)
}

#Preview("Show photos") {
    FeedPhotoStrip(photos: samplePhotos, loader: PreviewPhotoLoader(), onOpenEvent: {})
}

#Preview("Artist and community · AX5") {
    let event = Event(
        id: UUID(), name: "Night Fever", venueName: "Rogers Place", venueCity: "Edmonton",
        startsAt: Date(), year: 2026, source: "preview", sourceId: "artist",
        artistName: "Night Fever", tourName: "Under the Lights World Tour"
    )
    let item = FeedItem(
        id: UUID(), ownerID: UUID(), ownerDisplayName: "Maya Chen", ownerUsername: "maya",
        score: 9, note: "Three encores!", createdAt: Date(), event: event, photos: samplePhotos
    )
    ScrollView {
        VStack(spacing: 0) {
            ArtistFeedCard(
                post: ArtistPost(event: event, createdAt: Date(), average: 8.7, photos: samplePhotos),
                onOpenEvent: {}, loader: PreviewPhotoLoader()
            )
            FeedCardView(
                item: item, now: Date(), onOpenEvent: {}, onOpenFriend: {}, onIWasThere: {},
                loader: PreviewPhotoLoader()
            )
        }
        .padding(.horizontal, Spacing.lg)
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
