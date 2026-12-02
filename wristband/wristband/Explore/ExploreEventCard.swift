//
//  ExploreEventCard.swift
//  wristband
//
//  An event card in the Explore panel (issue #155). Source: docs/design/explore/V6Explore.dc.html
//  lines 99-113. The whole card is one button that selects the event's pin. Save and Interested
//  show state only; slice 4 turns them into buttons.
//

import SwiftUI

// MARK: - ExploreEventCard

struct ExploreEventCard: View {

    let event: ExploreEvent
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // V6Explore lines 99-113
    private static let photoHeight: CGFloat = 200
    private static let photoInset = Spacing.sm
    private static let circleSpacing = Spacing.xs
    private static let circleOpacity = 0.92
    private static let badgeHeight: CGFloat = 32
    private static let dateChipHeight: CGFloat = 28
    private static let dateChipRadius: CGFloat = 8
    private static let dateChipPadding: CGFloat = 10
    private static let dateChipOpacity = 0.6
    private static let dateChipGap = Spacing.xxs
    private static let dotDiameter: CGFloat = 8
    private static let avatarDiameter: CGFloat = 24
    private static let avatarOverlap: CGFloat = 6
    private static let avatarRingWidth: CGFloat = 2
    private static let maxAvatars = 3

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                photo
                details
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.cardAccessibilityLabel())
        .accessibilityHint("Shows it on the map")
    }

    // MARK: Photo

    private var photo: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.photoHeight)
            .background(placeholder)
            .overlay {
                if let url = event.imageURL {
                    AsyncImage(url: url) { phase in
                        phase.image?.resizable().scaledToFill()
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if event.friendsGoingCount > 0 { friendsBadge.padding(Self.photoInset) }
            }
            .overlay(alignment: .topTrailing) {
                stateCircles.padding(Self.photoInset)
            }
            .overlay(alignment: .bottomLeading) {
                dateChip.padding(Self.photoInset)
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous))
    }

    /// The poster gradient: also the loading and failed-image state.
    private var placeholder: some View {
        EllipticalGradient(
            stops: [
                .init(color: .wbPosterGlow, location: 0),
                .init(color: .wbPosterMid, location: 0.6),
                .init(color: .wbInk, location: 1),
            ],
            center: UnitPoint(x: 0.3, y: 0.18)
        )
    }

    private var friendsBadge: some View {
        Label("Friends going", systemImage: "person.2")
            .wbType(.controlLabel)
            .foregroundStyle(Color.wbInk)
            .padding(.horizontal, Spacing.sm)
            .frame(minHeight: Self.badgeHeight)
            .background(Color.wbPaper, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
    }

    private var stateCircles: some View {
        HStack(spacing: Self.circleSpacing) {
            stateCircle(event.isSaved ? "bookmark.fill" : "bookmark")
            stateCircle(event.myStatus == .interested ? "heart.fill" : "heart")
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func stateCircle(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .wbType(.controlLabel)
            .foregroundStyle(Color.wbInk)
            .frame(width: WBPillButtonStyle.visualHeight, height: WBPillButtonStyle.visualHeight)
            .background(Circle().fill(Color.wbPaper.opacity(Self.circleOpacity)))
    }

    private var dateChip: some View {
        HStack(spacing: Self.dateChipGap) {
            Text(event.dateChipMonth()).wbType(.exploreDateMonth)
            Text(event.dateChipDay()).wbType(.exploreDateDay)
        }
        .foregroundStyle(Color.wbPaper)
        .padding(.horizontal, Self.dateChipPadding)
        .frame(minHeight: Self.dateChipHeight)
        .background(
            RoundedRectangle(cornerRadius: Self.dateChipRadius, style: .continuous)
                .fill(Color.wbNight.opacity(Self.dateChipOpacity))
        )
        .accessibilityHidden(true)
    }

    // MARK: Details

    private var details: some View {
        let price = event.priceLabel.map { Text($0).wbType(.pillLabel).foregroundStyle(Color.wbInk) }
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .top, spacing: Spacing.sm) {
                textBlock
                if !dynamicTypeSize.isAccessibilitySize, let price {
                    Spacer(minLength: 0)
                    price
                }
            }
            if dynamicTypeSize.isAccessibilitySize, let price { price }
        }
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(event.name)
                .wbType(.exploreCardTitle)
                .foregroundStyle(Color.wbInk)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
            Text(venueLine)
                .wbType(.profileHandle)
                .foregroundStyle(Color.wbSecondary)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Circle()
                    .fill(Color.wbOrange)
                    .frame(width: Self.dotDiameter, height: Self.dotDiameter)
                    .accessibilityHidden(true)
                Text(event.cardWhenText())
                    .wbType(.detailNames)
                    .foregroundStyle(Color.wbInk)
            }
            if let friendsText = event.friendsGoingText { friendsRow(friendsText) }
        }
    }

    private var venueLine: String {
        [event.venueName, event.distanceText()].compactMap { $0 }.joined(separator: " · ")
    }

    private func friendsRow(_ text: String) -> some View {
        HStack(spacing: Spacing.xs) {
            HStack(spacing: -Self.avatarOverlap) {
                ForEach(event.friendsGoing.prefix(Self.maxAvatars)) { friend in
                    AvatarView(
                        url: friend.avatarURL,
                        initial: String((friend.displayName ?? friend.username ?? "?").prefix(1)).uppercased(),
                        seed: friend.id, diameter: Self.avatarDiameter, type: .overline
                    )
                    .overlay(Circle().strokeBorder(Color.wbPaper, lineWidth: Self.avatarRingWidth))
                }
            }
            Text(text)
                .wbType(.meta)
                .foregroundStyle(Color.wbInkMuted)
        }
        .padding(.top, Spacing.xxs)
    }
}

// MARK: - ExploreEventCardSkeleton

/// Static placeholder card: no shimmer, one combined label.
struct ExploreEventCardSkeleton: View {

    private static let photoHeight: CGFloat = 200
    private static let lineHeights: [CGFloat] = [20, 14, 14]
    private static let lineWidthShares: [CGFloat] = [0.6, 0.45, 0.7]
    private static let blockRadius: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            RoundedRectangle(cornerRadius: Radius.poster, style: .continuous)
                .fill(Color.wbFill)
                .frame(height: Self.photoHeight)
            ForEach(Self.lineHeights.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: Self.blockRadius, style: .continuous)
                    .fill(Color.wbFill)
                    .frame(height: Self.lineHeights[index])
                    .containerRelativeFrame(.horizontal) { width, _ in width * Self.lineWidthShares[index] }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading events")
    }
}

// MARK: - Previews

#if DEBUG
private func previewCard(_ event: ExploreEvent) -> some View {
    ExploreEventCard(event: event) {}
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.md)
        .background(Color.wbPaper)
}

private var previewBareEvent: ExploreEvent {
    ExploreEvent(
        id: UUID(), name: "Glass Coast with a Very Long Name That Must Never Truncate", category: .concert,
        venueName: "Midway", latitude: 53.5, longitude: -113.5,
        startsAt: ExploreFixtures.nightFever.startsAt
    )
}

#Preview("Card · friends, price, distance") {
    previewCard(ExploreFixtures.nightFever)
}

#Preview("Card · no image, price, friends") {
    previewCard(previewBareEvent)
}

#Preview("Card · saved, interested") {
    previewCard(ExploreFixtures.events[2])
}

#Preview("Card · AX5") {
    ScrollView { previewCard(ExploreFixtures.nightFever) }
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Card · skeleton") {
    ExploreEventCardSkeleton()
        .padding(.horizontal, Spacing.md)
        .background(Color.wbPaper)
}
#endif
