//
//  ExploreEventCard.swift
//  wristband
//
//  A show in the Explore panel: patterned date tile, name, where, and who's going.
//  Design: design/v8/Explore.dc.html. The row opens the show; Save sits beside it (a button inside
//  a button's label swallows taps) and Interested is in the long-press menu and on the show itself.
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

    private var isInterested: Bool { event.myStatus == .interested }

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.xs) {
            Button(action: onSelect) { row }
                .buttonStyle(.wbPress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([event.cardAccessibilityLabel(now: now), reason].compactMap { $0 }.joined(separator: ". "))
                .accessibilityHint("Shows details")
                .accessibilityAddTraits(.isButton)
            Button(action: onToggleSaved) {
                Image(systemName: event.isSaved ? "bookmark.fill" : "bookmark")
                    .wbType(.groupTitle)
                    .foregroundStyle(Color.wbInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: event.isSaved)
                    .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("Save")
            .accessibilityAddTraits(event.isSaved ? .isSelected : [])
        }
        .contextMenu {
            Button(event.isSaved ? "Remove from saved" : "Save", systemImage: event.isSaved ? "bookmark.slash" : "bookmark",
                   action: onToggleSaved)
            // No "interested" in a show that's over.
            if !event.isPast(now: now) {
                Button(isInterested ? "Not interested" : "Interested", systemImage: isInterested ? "heart.slash" : "heart",
                       action: onToggleInterested)
            }
        }
    }

    private var row: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
        return layout {
            ShowTile(style: BandStyle(eventID: event.id), month: event.dateChipMonth(), day: event.dateChipDay(),
                     photo: event.pinImageURL, fallbackPhoto: event.pinImageURL.flatMap(event.alternateImageURL))
            VStack(alignment: .leading, spacing: 3) {
                Text(event.name)
                    .wbType(.exploreCardTitle)
                    .foregroundStyle(Color.wbInk)
                Text(detail)
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
                if let friends = event.friendsGoingText {
                    HStack(spacing: 6) {
                        AvatarStack(friends: event.friendsGoing)
                        note(friends)
                    }
                } else if let reason {
                    note(reason)
                } else if let status = event.myStatus {
                    note(status == .going ? "You're going" : "You're interested")
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    private func note(_ text: String) -> some View {
        Text(text).wbType(.controlLabel).foregroundStyle(Color.wbInk)
    }

    /// "Rogers Place · 8 PM · 1.2 km · From $79"; a show that's over has no price.
    private var detail: String {
        [event.venueName, event.isPast(now: now) ? "Past" : event.pinTimeText(), event.distanceText(),
         event.isPast(now: now) ? nil : event.priceLabel]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - ExploreEventCardSkeleton

struct ExploreEventCardSkeleton: View {
    var body: some View {
        HStack(spacing: Spacing.sm) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.wbFill)
                .frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Capsule().fill(Color.wbFill).frame(width: 170, height: 18)
                Capsule().fill(Color.wbFill).frame(width: 210, height: 13)
            }
            Spacer(minLength: 0)
        }
        .wbSkeleton("Loading events")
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
