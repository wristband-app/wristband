//
//  ExploreEventDetail.swift
//  wristband
//
//  Detail mode of the Explore panel. `ExploreEventDetailHeader` sits in the panel's drag zone
//  (title, when, where, close); `ExploreEventDetailBody` scrolls (sleeps to go, I'm going, the band
//  you'll collect, art, rows). Design: design/v8/Upcoming.dc.html.
//  No photo pager: a show has one photo.
//

import MapKit
import SwiftUI

// MARK: - ExploreEventDetailHeader

struct ExploreEventDetailHeader: View {

    let event: ExploreEvent
    /// The view model's clock; decides whether the show is over.
    let now: Date
    let onClose: () -> Void

    @AccessibilityFocusState private var titleHasFocus: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(event.name)
                    .wbType(.emptyTitle)
                    .foregroundStyle(Color.wbInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleHasFocus)
                Text(event.detailWhenText(now: now))
                    .wbType(.importTitle)
                    .foregroundStyle(Color.wbInk)
                Text(event.detailSubtitle)
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
            }
            Spacer(minLength: 0)
            ExploreCloseButton(hint: "Back to the event list", action: onClose)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.xs)
        .task(id: event.id) {
            await Task.yield()
            titleHasFocus = true
        }
    }
}

// MARK: - ExploreCloseButton

/// The 36pt × with a 44pt hit area, shared by the detail header and the venue list header.
struct ExploreCloseButton: View {

    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .wbType(.controlLabel)
                .foregroundStyle(Color.wbInk)
                .frame(width: WBPillButtonStyle.visualHeight, height: WBPillButtonStyle.visualHeight)
                .background(Circle().fill(Color.wbFill))
                .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel("Close")
        .accessibilityHint(hint)
    }
}

// MARK: - ExploreEventDetailBody

struct ExploreEventDetailBody: View {

    let event: ExploreEvent
    let now: Date
    let viewModel: ExploreViewModel

    @State private var showsTickets = false
    @State private var showsCalendar = false
    @State private var showsPhotoCredit = false
    @State private var location: ExploreViewModel.VenueLocation = .checking

    private var canRoute: Bool { location == .precise }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let buttonHeight: CGFloat = 54
    private static let photoHeight: CGFloat = 220
    private static let rowHeight: CGFloat = 60
    private static let iconWidth: CGFloat = 40

    private var isGoing: Bool { event.myStatus == .going }
    private var isInterested: Bool { event.myStatus == .interested }
    private var style: BandStyle { BandStyle(eventID: event.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let sleeps = event.sleeps(now: now) { countdown(sleeps).padding(.bottom, Spacing.md) }
                buttons
                if isGoing, !event.isPast(now: now) {
                    // The band you'll collect, waiting.
                    WristbandView(
                        wristband: Wristband(eventName: event.name, venueName: "Yours after the show", date: event.startsAt,
                                             score: nil, serial: nil, eventID: event.id),
                        size: .row, variant: .notLogged
                    )
                    .padding(.top, Spacing.md)
                    .transition(.scale(scale: 0.8, anchor: .top).combined(with: .opacity))
                }
                photo.padding(.top, Spacing.md)
                if let credit = event.photoCredit { creditCaption(credit).padding(.top, Spacing.xxs) }
                rows.padding(.top, Spacing.xs)
            }
            .wbAnimation(Motion.arrival, value: isGoing)
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.md)
        }
        .task(id: event.id) { await checkLocation() }
        .sheet(isPresented: $showsTickets) {
            if let url = event.ticketURL { SafariView(url: url) }
        }
        .sheet(isPresented: $showsCalendar) {
            ExploreCalendarEditor(event: event)
        }
        .sheet(isPresented: $showsPhotoCredit) {
            if let url = event.photoCredit?.pageURL { SafariView(url: url) }
        }
    }

    private func checkLocation() async {
        location = .checking
        let result = await viewModel.venueLocation(for: event.id)
        if !Task.isCancelled { location = result }
    }

    // MARK: Countdown

    private func countdown(_ sleeps: Int) -> some View {
        HStack(spacing: Spacing.sm) {
            if sleeps == 0 {
                Text("Tonight").wbType(.bigStat)
            } else {
                Text(sleeps, format: .number).wbType(.displayBig)
                Text(sleeps == 1 ? "sleep\nto go" : "sleeps\nto go").wbType(.groupTitle)
            }
            Spacer(minLength: 0)
            if !event.friendsGoing.isEmpty, !dynamicTypeSize.isAccessibilitySize {
                AvatarStack(friends: event.friendsGoing, diameter: 40, type: .avatarSmall)
            }
        }
        .foregroundStyle(Color.wbInk)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sleeps == 0 ? "Tonight" : "\(sleeps) \(sleeps == 1 ? "sleep" : "sleeps") to go")
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: Spacing.xs) {
            if !event.isPast(now: now) {
                Button { viewModel.toggleGoing(event.id) } label: {
                    HStack(spacing: Spacing.xs) {
                        if isGoing { Image(systemName: "checkmark").transition(.scale.combined(with: .opacity)) }
                        Text(isGoing ? "You're going" : "I'm going")
                    }
                    .wbType(.buttonLabel)
                    .foregroundStyle(isGoing ? Color.wbInk : Color.white)
                    .padding(.horizontal, Spacing.md)
                    .frame(maxWidth: .infinity, minHeight: Self.buttonHeight)
                    .background(isGoing ? Color.wbFill : Color.wbOrange, in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.wbPress)
                .accessibilityAddTraits(isGoing ? [.isToggle, .isSelected] : .isToggle)
                circleButton(isInterested ? "heart.fill" : "heart", label: "Interested") { viewModel.toggleInterested(event.id) }
                    .symbolEffect(.bounce, value: isInterested)
                    .accessibilityAddTraits(isInterested ? [.isToggle, .isSelected] : .isToggle)
            }
            circleButton(event.isSaved ? "bookmark.fill" : "bookmark", label: "Save") { viewModel.toggleSaved(event.id) }
                .symbolEffect(.bounce, value: event.isSaved)
                .accessibilityAddTraits(event.isSaved ? [.isToggle, .isSelected] : .isToggle)
        }
    }

    private func circleButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .wbType(.groupTitle)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(Color.wbInk)
                .frame(width: Self.buttonHeight, height: Self.buttonHeight)
                .background(Color.wbFill, in: .circle)
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel(label)
    }

    private func openDirections() {
        event.mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }

    // MARK: Photo

    private var photo: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.photoHeight)
            .background { BandPattern(pattern: style.pattern, scale: 2.4).background(style.color) }
            .overlay {
                if let url = event.posterImageURL {
                    ExploreArtwork(event: event, url: url) { phase in
                        phase.image?.resizable().scaledToFill()
                    }
                }
            }
            .clipShape(.rect(cornerRadius: Radius.sheet, style: .continuous))
            .accessibilityHidden(true)
    }

    /// "Photo: Raph_PH · CC BY 2.0", a link to the photo's Commons page when there is one.
    @ViewBuilder
    private func creditCaption(_ credit: PhotoCredit) -> some View {
        let caption = Text(credit.captionText)
            .wbType(.finePrint)
            .foregroundStyle(Color.wbSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        if credit.pageURL != nil {
            Button { showsPhotoCredit = true } label: {
                caption
                    .frame(minHeight: Spacing.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(credit.accessibilityLabel)
            .accessibilityAddTraits(.isLink)
            .accessibilityHint("Opens the photo's page on Wikimedia Commons")
        } else {
            caption
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(credit.accessibilityLabel)
        }
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 0) {
            if let friendsText = event.friendsGoingText { friendsRow(friendsText) }
            venueRow
            if canRoute { directionsRow } else if location == .unavailable { retryLocationRow }
            if !event.isPast(now: now) {
                if event.priceLabel != nil || event.ticketURL != nil { ticketsRow }
                calendarRow
            }
        }
    }

    private func friendsRow(_ text: String) -> some View {
        Button { viewModel.showFriendsGoing(event.id) } label: {
            row(showsHairline: true) {
                AvatarStack(friends: event.friendsGoing)
                Text(text).wbType(.exploreRow).foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                chevron
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.replacingOccurrences(of: " + ", with: " and "))
        .accessibilityHint("Shows friends going")
    }

    @ViewBuilder
    private var venueRow: some View {
        if canRoute {
            mappedVenue
        } else {
            row(showsHairline: true) {
                icon("mappin")
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.calendarLocation).wbType(.exploreRow).foregroundStyle(Color.wbInk)
                    if location == .cityOnly {
                        Text("Approximate location · City centre")
                            .wbType(.caption).foregroundStyle(Color.wbSecondary)
                    } else if location == .unavailable {
                        Text("Couldn’t verify the venue location.")
                            .wbType(.caption).foregroundStyle(Color.wbSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var directionsRow: some View {
        Button { openDirections() } label: {
            row(showsHairline: true) {
                icon("location.north")
                Text("Directions").wbType(.exploreRow).foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                chevron
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Apple Maps")
    }

    private var retryLocationRow: some View {
        Button("Retry location check") { Task { await checkLocation() } }
            .buttonStyle(.wbPill)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.xxs)
    }

    private var mappedVenue: some View {
        Button { event.mapItem.openInMaps() } label: {
            row(showsHairline: true) {
                icon("mappin")
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.venueName).wbType(.exploreRow).foregroundStyle(Color.wbInk)
                    if let detail = event.venueDetailText() {
                        Text(detail).wbType(.caption).foregroundStyle(Color.wbSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                chevron
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([event.venueName, event.venueDetailText(spoken: true)].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Shows the venue in Apple Maps")
    }

    @ViewBuilder
    private var ticketsRow: some View {
        if event.ticketURL != nil {
            Button { showsTickets = true } label: { ticketsContent }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(event.ticketsRowTitle), Get tickets")
                .accessibilityHint("Opens the ticket page")
        } else {
            ticketsContent
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(event.ticketsRowTitle)
        }
    }

    private var ticketsContent: some View {
        row(showsHairline: true) {
            icon("ticket")
            Text(event.ticketsRowTitle).wbType(.exploreRow).foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
            if event.ticketURL != nil {
                Text("Get tickets").wbType(.importTitle).foregroundStyle(Color.wbInk)
            }
        }
    }

    private var calendarRow: some View {
        Button { showsCalendar = true } label: {
            row(showsHairline: false) {
                icon("calendar")
                Text("Add to calendar").wbType(.exploreRow).foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                chevron
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens your calendar")
    }

    private func row<Content: View>(showsHairline: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: Spacing.sm, content: content)
            .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if showsHairline { Rectangle().fill(Color.wbHairline).frame(height: 1) }
            }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .wbType(.exploreRow)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .foregroundStyle(Color.wbInk)
            .frame(width: Self.iconWidth, height: Self.iconWidth)
            .background(Color.wbFill, in: .circle)
            .accessibilityHidden(true)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .wbType(.caption)
            .foregroundStyle(Color.wbSecondary)
            .accessibilityHidden(true)
    }
}

// MARK: - Previews

#if DEBUG
private func previewDetail(_ event: ExploreEvent) -> some View {
    VStack(spacing: 0) {
        ExploreEventDetailHeader(event: event, now: ExploreFixtures.reference, onClose: {})
        ExploreEventDetailBody(event: event, now: ExploreFixtures.reference, viewModel: ExploreViewModel(
            repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil },
            now: { ExploreFixtures.reference }, userLocation: { nil }, locationAccess: { .allowed },
            searchRepository: PreviewSearchRepository()
        ))
    }
    .background(Color.wbPaper)
}

private var previewSparse: ExploreEvent {
    ExploreEvent(
        id: UUID(), name: "Glass Coast with a Very Long Name That Must Never Truncate", category: .concert,
        venueName: "Midway", latitude: 53.5, longitude: -113.5, startsAt: ExploreFixtures.nightFever.startsAt
    )
}

#Preview("Detail · V6ExploreEvent") { previewDetail(ExploreFixtures.nightFever) }

#Preview("Detail · going") {
    var event = ExploreFixtures.nightFever
    event.myStatus = .going
    return previewDetail(event)
}

#Preview("Detail · no doors, no distance") {
    var event = ExploreFixtures.nightFever
    event.doorsAt = nil
    event.distanceMeters = nil
    return previewDetail(event)
}

#Preview("Detail · no price, link") {
    var event = ExploreFixtures.nightFever
    event.priceMinCents = nil
    event.priceCurrency = nil
    return previewDetail(event)
}

#Preview("Detail · no price, no link") { previewDetail(previewSparse) }

#Preview("Detail · past show (no image, price or tickets)") {
    previewDetail(ExploreFixtures.pastShow)
}

#Preview("Detail · photo credit") { previewDetail(ExploreFixtures.creditedPhoto) }

#Preview("Detail · photo credit AX5") {
    previewDetail(ExploreFixtures.creditedPhoto).environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Detail · AX5") {
    previewDetail(ExploreFixtures.nightFever).environment(\.dynamicTypeSize, .accessibility5)
}
#endif
