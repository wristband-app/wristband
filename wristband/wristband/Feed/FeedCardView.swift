//
//  FeedCardView.swift
//  wristband
//
//  One community wristband in the Feed (V4Home lines 59-66): avatar row, the ink band, the
//  optional note, likes, one-level replies, and the "I was there too" pill.
//

import SwiftUI

/// Everyone you can see who was at one show: who, the band, photos, a note, and what you can do.
struct FeedCardView: View {

    let show: FeedShow
    let now: Date
    /// You have a wristband for this show too.
    var isLogged = false
    let onOpenEvent: () -> Void
    let onOpenFriend: (FriendRef) -> Void
    let onIWasThere: () -> Void
    var social: WristbandSocialCounts = WristbandSocialCounts()
    var onLike: () -> Void = {}
    var onReplies: () -> Void = {}
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var lead: FeedItem { show.lead }
    private var isGroup: Bool { show.posts.count > 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            header
            Button(action: onOpenEvent) {
                WristbandView(wristband: show.wristband, size: .row, variant: .friend(ownerFirstName: lead.ownerFirstName),
                              scoreText: show.average)
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel(isGroup ? "\(show.event.name), \(show.event.venueName)" : bandLabel)
            .accessibilityHint("Opens the show")
            FeedPhotoStrip(photos: show.photos, loader: loader, onOpenEvent: onOpenEvent)
            if let note = lead.trimmedNote {
                Text(isGroup ? "\(Text(lead.ownerFirstName).font(.wbHeadline)) \(note)" : "\(note)")
                    .wbType(.body)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            actions
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var bandLabel: String {
        WristbandAccessibilityLabel.label(for: show.wristband, variant: .friend(ownerFirstName: lead.ownerFirstName))
    }

    // MARK: Header

    private var detail: String {
        let time = FeedTime.label(for: show.newest, now: now, calendar: .current)
        return show.average.map { "\($0) between them · \(time)" } ?? time
    }

    private var spokenHeader: String {
        let time = FeedTime.spokenLabel(for: show.newest, now: now, calendar: .current)
        return "\(show.names) \(isGroup ? "were" : "was") there, " + (show.average.map { "\($0) out of 10 between them, " } ?? "") + time
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
        return Button {
            if isGroup { onOpenEvent() } else { onOpenFriend(lead.owner) }
        } label: {
            layout {
                AvatarStack(friends: show.posts.map(\.owner), diameter: 36, type: .avatarSmall)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(Text(show.names).font(.wbHeadline)) \(isGroup ? "were" : "was") there")
                        .wbType(.body)
                        .foregroundStyle(Color.wbInk)
                    Text(detail)
                        .wbType(.caption)
                        .foregroundStyle(Color.wbSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenHeader)
        .accessibilityHint(isGroup ? "Opens the show" : "Opens \(lead.ownerName)'s profile")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Actions

    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        return layout {
            Button(action: onLike) {
                count(social.likeCount, systemImage: social.liked ? "heart.fill" : "heart")
                    .symbolEffect(.bounce, value: social.liked)
            }
            .buttonStyle(.wbPress)
            .sensoryFeedback(Haptics.selection(), trigger: social.liked)
            .accessibilityLabel(social.liked ? "Unlike, \(social.likeCount) likes" : "Like, \(social.likeCount) likes")
            Button(action: onReplies) { count(social.replyCount, systemImage: "bubble") }
                .buttonStyle(.wbPress)
                .accessibilityLabel(social.replyCount == 1 ? "1 reply" : "\(social.replyCount) replies")
                .accessibilityHint("Opens replies")
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if isLogged {
                Label("You too", systemImage: "checkmark")
                    .wbType(.pillLabel)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityLabel("You were there too")
                    .transition(.opacity)
            } else {
                Button("I was there too", action: onIWasThere)
                    .buttonStyle(WBPillButtonStyle(.fill))
                    .accessibilityHint("Opens the Log sheet for \(show.event.name).")
            }
        }
    }

    private func count(_ value: Int, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
            if value > 0 {
                Text(value, format: .number)
                    .contentTransition(.numericText(value: Double(value)))
            }
        }
        .wbType(.pillLabel)
        .foregroundStyle(Color.wbInk)
        .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget, alignment: .leading)
        .contentShape(Rectangle())
        .wbAnimation(Motion.flick, value: value)
    }
}

#if DEBUG
#Preview("FeedCardView") {
    let now = Date()
    let items = FeedFixtures.items(now: now)
    ScrollView {
        VStack(spacing: 0) {
            FeedCardView(show: FeedShow(posts: FeedFixtures.crowd(now: now)), now: now, onOpenEvent: {}, onOpenFriend: { _ in },
                         onIWasThere: {}, social: WristbandSocialCounts(likeCount: 12, replyCount: 3, liked: true))
            FeedCardView(show: FeedShow(posts: [items[1]]), now: now, onOpenEvent: {}, onOpenFriend: { _ in }, onIWasThere: {})
        }
        .padding(.horizontal, Spacing.lg)
    }
}
#endif

// MARK: - WereYouThereCard

/// Asks about a show you said you were going to, once it's over.
struct WereYouThereCard: View {
    let event: Event
    let now: Date
    let onYes: () -> Void
    let onMissed: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let buttons = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(LastNight.overline(for: event.startsAt, now: now, calendar: .current))
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
                Text("Were you there?")
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, Spacing.xxs)
            WristbandView(
                wristband: Wristband(eventName: event.name, venueName: event.venueName, date: event.startsAt,
                                     score: nil, serial: nil, eventID: event.id),
                size: .row, variant: .notLogged
            )
            buttons {
                Button("I was there", action: onYes).buttonStyle(.wbOrange)
                Button("Missed it", action: onMissed).buttonStyle(.wbWhite)
                    .accessibilityHint("Hides this card")
            }
        }
        .padding(Spacing.md)
        .background(Color.wbFill, in: .rect(cornerRadius: Radius.sheet, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("Were you there?") {
    WereYouThereCard(event: FeedFixtures.items()[0].event, now: Date(), onYes: {}, onMissed: {}).padding(Spacing.lg)
}
#Preview("Were you there? · AX5") {
    ScrollView { WereYouThereCard(event: FeedFixtures.items()[0].event, now: Date(), onYes: {}, onMissed: {}).padding(Spacing.lg) }
        .environment(\.dynamicTypeSize, .accessibility5)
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
        .accessibilityElement(children: .contain)
    }

    private var details: some View {
        let event = post.event
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.sm))
        return layout {
            ShowTile(event: event, side: 76)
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
                show: FeedShow(posts: [item]), now: Date(), onOpenEvent: {}, onOpenFriend: { _ in }, onIWasThere: {},
                loader: PreviewPhotoLoader()
            )
        }
        .padding(.horizontal, Spacing.lg)
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
