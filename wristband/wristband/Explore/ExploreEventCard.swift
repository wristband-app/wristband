//
//  ExploreEventCard.swift
//  wristband
//
//  An event card in the Explore panel (issue #155). Source: docs/design/explore/V6Explore.dc.html
//  lines 99-113. The card is one button that opens the event's detail. Save and Interested are
//  sibling buttons laid over its photo corner (a button inside a button's label swallows taps).
//

import SwiftUI

// MARK: - ExploreEventCard

struct ExploreEventCard: View {

    let event: ExploreEvent
    /// The view model's clock; decides whether the show is over.
    let now: Date
    let onSelect: () -> Void
    let onToggleSaved: () -> Void
    let onToggleInterested: () -> Void
    var reason: String? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // V6Explore lines 99-113
    private static let photoHeight: CGFloat = 200
    private static let photoInset = Spacing.sm
    /// The 44pt hit area around the 36pt circle, per side.
    private static let circleHitInset = (Spacing.touchTarget - WBPillButtonStyle.visualHeight) / 2
    private static let circleOpacity = 0.92
    private static let badgeHeight: CGFloat = 32
    private static let dateChipHeight: CGFloat = 28
    private static let dateChipRadius: CGFloat = 8
    private static let dateChipPadding: CGFloat = 10
    private static let dateChipOpacity = 0.6
    private static let dateChipGap = Spacing.xxs
    private static let dotDiameter: CGFloat = 8

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                photo
                details
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([event.cardAccessibilityLabel(now: now), reason].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint("Shows details")
        .overlay(alignment: .topTrailing) {
            stateCircles.padding(Self.photoInset - Self.circleHitInset)
        }
    }

    // MARK: Photo

    private var photo: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.photoHeight)
            .background(ExplorePosterBackground())
            .overlay {
                if let url = event.posterImageURL {
                    ExploreArtwork(event: event, url: url) { phase in
                        phase.image?.resizable().scaledToFill()
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if event.friendsGoingCount > 0 { friendsBadge.padding(Self.photoInset) }
            }
            .overlay(alignment: .bottomLeading) {
                dateChip.padding(Self.photoInset)
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous))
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
        HStack(spacing: 0) {
            stateCircle(
                event.isSaved ? "bookmark.fill" : "bookmark", label: "Save", isOn: event.isSaved, action: onToggleSaved
            )
            // No "interested" in a show that's over.
            if !event.isPast(now: now) { stateCircle(
                event.myStatus == .interested ? "heart.fill" : "heart", label: "Interested",
                isOn: event.myStatus == .interested, action: onToggleInterested
            ) }
        }
    }

    private func stateCircle(_ symbol: String, label: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .wbType(.controlLabel)
                .foregroundStyle(Color.wbInk)
                .frame(width: WBPillButtonStyle.visualHeight, height: WBPillButtonStyle.visualHeight)
                .background(Circle().fill(Color.wbPaper.opacity(Self.circleOpacity)))
                .padding(Self.circleHitInset)
                .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
        // A show that's over has no price to show.
        let price = event.isPast(now: now) ? nil : event.priceLabel.map { Text($0).wbType(.pillLabel).foregroundStyle(Color.wbInk) }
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
                Text(event.cardWhenText(now: now))
                    .wbType(.detailNames)
                    .foregroundStyle(Color.wbInk)
            }
            if let reason {
                Text(reason)
                    .wbType(.profileHandle)
                    .foregroundStyle(Color.wbInkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let friendsText = event.friendsGoingText { friendsRow(friendsText) }
        }
    }

    private var venueLine: String {
        [event.venueName, event.distanceText()].compactMap { $0 }.joined(separator: " · ")
    }

    private func friendsRow(_ text: String) -> some View {
        HStack(spacing: Spacing.xs) {
            ExploreAvatarStack(friends: event.friendsGoing)
            Text(text)
                .wbType(.meta)
                .foregroundStyle(Color.wbInkMuted)
        }
        .padding(.top, Spacing.xxs)
    }
}

// MARK: - ExplorePosterBackground

/// The poster gradient: behind an event photo, and the loading and failed-image state.
struct ExplorePosterBackground: View {
    var body: some View {
        EllipticalGradient(
            stops: [
                .init(color: .wbPosterGlow, location: 0),
                .init(color: .wbPosterMid, location: 0.6),
                .init(color: .wbInk, location: 1),
            ],
            center: UnitPoint(x: 0.3, y: 0.18)
        )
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
private func previewCard(_ event: ExploreEvent, reason: String? = nil) -> some View {
    ExploreEventCard(event: event, now: ExploreFixtures.reference, onSelect: {}, onToggleSaved: {}, onToggleInterested: {}, reason: reason)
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

#Preview("Card · past show") {
    previewCard(ExploreFixtures.pastShow)
}

#Preview("Card · AX5") {
    ScrollView { previewCard(ExploreFixtures.nightFever, reason: "You follow Night Fever") }
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Card · skeleton") {
    ExploreEventCardSkeleton()
        .padding(.horizontal, Spacing.md)
        .background(Color.wbPaper)
}
#endif
