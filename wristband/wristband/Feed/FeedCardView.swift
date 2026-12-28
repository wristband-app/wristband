//
//  FeedCardView.swift
//  wristband
//
//  One post in the Feed, photo first: who and where, the photos edge to edge with the band strapped
//  over their lower edge, likes, one-level replies, the "I was there too" pill and the note.
//  Design: "A. Strapped on", https://claude.ai/artifact/UQoozNijDgLsEVZJ9ikRhY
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
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, Spacing.lg)
            if show.photos.isEmpty {
                note(.noteBody).padding(.top, Spacing.xxs).padding(.bottom, Spacing.xs)
            } else {
                FeedPhotoPager(photos: show.photos, loader: loader, onOpenEvent: onOpenEvent)
                    .padding(.top, Spacing.xs)
            }
            FeedBand(wristband: show.wristband, variant: .friend(ownerFirstName: lead.ownerFirstName),
                     place: show.event.venueCity, scoreText: show.average, overlapsPhoto: !show.photos.isEmpty,
                     label: isGroup ? "\(show.event.name), \(show.event.venueName)" : bandLabel, onOpenEvent: onOpenEvent)
            actions
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xxs)
            if !show.photos.isEmpty { note(.body) }
        }
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    /// A caption under a photo says whose it is; on its own under one person's name it doesn't need to.
    @ViewBuilder
    private func note(_ type: WBType) -> some View {
        if let note = lead.trimmedNote {
            Text(isGroup || !show.photos.isEmpty ? "\(Text(lead.ownerFirstName).font(.wbHeadline)) \(note)" : "\(note)")
                .wbType(type)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xxs)
        }
    }

    private var bandLabel: String {
        WristbandAccessibilityLabel.label(for: show.wristband, variant: .friend(ownerFirstName: lead.ownerFirstName))
    }

    // MARK: Header

    private var spokenHeader: String {
        let time = FeedTime.spokenLabel(for: show.newest, now: now, calendar: .current)
        return "\(show.names) \(isGroup ? "were" : "was") at \(show.event.venueName), " + (show.average.map { "\($0) out of 10 between them, " } ?? "") + time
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
                    Text(show.names)
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                    Text(show.event.venueName)
                        .wbType(.caption)
                        .foregroundStyle(Color.wbSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(FeedTime.label(for: show.newest, now: now, calendar: .current))
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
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
            WasTherePill(title: "I was there too", eventName: show.event.name, isLogged: isLogged, action: onIWasThere)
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
            FeedCardView(show: FeedShow(posts: FeedFixtures.crowd(now: now, photos: samplePhotos)), now: now, onOpenEvent: {},
                         onOpenFriend: { _ in }, onIWasThere: {},
                         social: WristbandSocialCounts(likeCount: 12, replyCount: 3, liked: true), loader: PreviewPhotoLoader())
            FeedPostDivider()
            FeedCardView(show: FeedShow(posts: [items[1]]), now: now, onOpenEvent: {}, onOpenFriend: { _ in }, onIWasThere: {})
        }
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

/// A show by an artist you follow, with photos from people who were there.
struct ArtistFeedCard: View {
    let post: ArtistPost
    /// You have a wristband for this show.
    var isLogged = false
    let onOpenEvent: () -> Void
    let onIWasThere: () -> Void
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var event: Event { post.event }

    private var wristband: Wristband {
        Wristband(eventName: event.artistName ?? event.name, venueName: event.venueName, date: event.startsAt,
                  score: nil, serial: nil, eventID: event.id)
    }

    /// "Son of Spergy", else the city.
    private var place: String? {
        if let tour = event.tourName, !tour.isEmpty { tour } else { event.venueCity }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, Spacing.lg)
            if !post.photos.isEmpty {
                FeedPhotoPager(photos: post.photos, loader: loader, onOpenEvent: onOpenEvent)
                    .padding(.top, Spacing.xs)
            }
            FeedBand(wristband: wristband, variant: isLogged ? .yours : .notLogged, place: place,
                     overlapsPhoto: !post.photos.isEmpty,
                     label: WristbandAccessibilityLabel.label(for: wristband, variant: isLogged ? .yours : .notLogged),
                     onOpenEvent: onOpenEvent)
            footer
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xxs)
        }
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.md)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        let style = BandStyle(eventID: event.id)
        return Button(action: onOpenEvent) {
            HStack(spacing: Spacing.sm) {
                BandPattern(pattern: style.pattern)
                    .background(style.color)
                    .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                    .clipShape(.rect(cornerRadius: Radius.field, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.artistName ?? event.name)
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                    Text(event.venueName)
                        .wbType(.caption)
                        .foregroundStyle(Color.wbSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the show")
    }

    private var footer: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            Group {
                if let average = post.average {
                    Text("\(average, format: .number.precision(.fractionLength(1))) average")
                } else if !post.photos.isEmpty {
                    Text("Photos from people who were there")
                }
            }
            .wbType(.caption)
            .foregroundStyle(Color.wbSecondary)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            WasTherePill(title: "I was there", eventName: event.name, isLogged: isLogged, action: onIWasThere)
        }
        .frame(minHeight: Spacing.touchTarget)
    }
}

// MARK: - Shared pieces

/// The quiet button that logs the show, or a note that you already have.
private struct WasTherePill: View {
    let title: String
    let eventName: String
    let isLogged: Bool
    let action: () -> Void

    var body: some View {
        if isLogged {
            Label("You too", systemImage: "checkmark")
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityLabel("You were there too")
                .transition(.opacity)
        } else {
            Button(title, action: action)
                .buttonStyle(WBPillButtonStyle(.fill))
                .accessibilityHint("Opens the Log sheet for \(eventName).")
        }
    }
}

/// Splits two posts: a full-width strip, heavier than the 1pt hairline used inside lists.
struct FeedPostDivider: View {
    var body: some View {
        Rectangle().fill(Color.wbHairline).frame(height: Spacing.xs).accessibilityHidden(true)
    }
}

/// The show's band. With a photo above, it straddles the photo's lower edge like a sticker.
private struct FeedBand: View {
    let wristband: Wristband
    let variant: WristbandView.Variant
    let place: String?
    var scoreText: String? = nil
    let overlapsPhoto: Bool
    let label: String
    let onOpenEvent: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Half a 64pt band and its white edge.
    private static let overlap: CGFloat = 36

    private var edge: AnyShape {
        dynamicTypeSize.isAccessibilitySize
            ? AnyShape(.rect(cornerRadius: Radius.sheet + Spacing.xxs, style: .continuous))
            : AnyShape(.capsule)
    }

    var body: some View {
        Button(action: onOpenEvent) {
            WristbandView(wristband: wristband, size: .row, variant: variant, scoreText: scoreText, place: place)
                .padding(Spacing.xxs)
                .background(Color.wbPaper, in: edge)
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel(label)
        .accessibilityHint("Opens the show")
        .padding(.horizontal, Spacing.md) // the white edge takes the other 4pt of the 20pt margin
        .padding(.top, overlapsPhoto ? -Self.overlap : Spacing.xxs)
    }
}

/// Photos edge to edge, one at a time.
private struct FeedPhotoPager: View {
    let photos: [WristbandPhoto]
    let loader: any WristbandPhotoLoading
    let onOpenEvent: () -> Void
    @State private var current: UUID?

    private var page: Int { (photos.firstIndex { $0.id == current } ?? 0) + 1 }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    Button(action: onOpenEvent) {
                        // One shape for every photo: its real one isn't known until it loads, and the feed would jump.
                        WristbandPhotoTile(path: photo.path, loader: loader, aspectRatio: 4 / 5, cornerRadius: 0)
                            .containerRelativeFrame(.horizontal)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                    .accessibilityHint("Opens the show")
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .overlay(alignment: .topTrailing) {
            if photos.count > 1 {
                Text("\(page)/\(photos.count)")
                    .wbType(.metaStrong)
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xxs)
                    .background(Color.wbInk, in: .capsule)
                    .padding(Spacing.sm)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

#if DEBUG
private let samplePhotos = (0..<4).map {
    WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "sample-\($0)", position: $0)
}

#Preview("Show photos") {
    FeedPhotoPager(photos: samplePhotos, loader: PreviewPhotoLoader(), onOpenEvent: {})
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
                onOpenEvent: {}, onIWasThere: {}, loader: PreviewPhotoLoader()
            )
            FeedPostDivider()
            FeedCardView(
                show: FeedShow(posts: [item]), now: Date(), onOpenEvent: {}, onOpenFriend: { _ in }, onIWasThere: {},
                loader: PreviewPhotoLoader()
            )
        }
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
