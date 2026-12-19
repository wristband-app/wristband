//
//  ExploreEventDetail.swift
//  wristband
//
//  Detail mode of the Explore panel (issue #156). `ExploreEventDetailHeader` sits in the panel's
//  drag zone (title, subtitle, close, stats); `ExploreEventDetailBody` scrolls (I'm going,
//  Directions, photo, rows). Source: docs/design/explore/V6ExploreEvent.dc.html lines 84-130.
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

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleHasFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(event.name)
                        .wbType(.emptyTitle)
                        .foregroundStyle(Color.wbInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleHasFocus)
                    Text(event.detailSubtitle)
                        .wbType(.body)
                        .foregroundStyle(Color.wbSecondary)
                }
                Spacer(minLength: 0)
                ExploreCloseButton(hint: "Back to the event list", action: onClose)
            }
            // At accessibility sizes the stats scroll with the body so the middle height still shows content.
            if !dynamicTypeSize.isAccessibilitySize { ExploreEventStats(event: event, now: now).padding(.top, Spacing.md) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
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

// MARK: - ExploreEventStats

/// DATE, DOORS, AWAY (only with a distance) and TICKETS. Four columns, or one row each at accessibility sizes.
struct ExploreEventStats: View {

    let event: ExploreEvent
    let now: Date
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Stat: Identifiable {
        let label: String
        let value: String
        let spoken: String
        var id: String { label }
    }

    private var stats: [Stat] {
        var stats = [
            Stat(label: "DATE", value: event.dateStatText(now: now), spoken: event.dateStatAccessibilityText(now: now)),
            Stat(label: "DOORS", value: event.doorsText(), spoken: event.doorsAccessibilityText()),
        ]
        if let distance = event.distanceText() {
            stats.append(Stat(label: "AWAY", value: distance, spoken: "Away, \(event.distanceText(spoken: true) ?? distance)"))
        }
        // A show that's over has no tickets to sell.
        if !event.isPast(now: now) {
            stats.append(Stat(
                label: "TICKETS", value: event.ticketsStatText,
                spoken: "Tickets, \(event.priceLabel?.lowercasedFirst ?? (event.ticketURL == nil ? "not listed" : "see tickets"))"
            ))
        }
        return stats
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                ForEach(stats) { stat in
                    VStack(alignment: .leading, spacing: 0) {
                        label(stat.label)
                        value(stat.value)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Spacing.xs)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(stat.spoken)
                }
            }
        } else {
            ExploreStatColumns {
                ForEach(Array(stats.enumerated()), id: \.element.id) { index, stat in
                    VStack(alignment: .leading, spacing: Self.valueGap) {
                        label(stat.label)
                        value(stat.value)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, index == 0 ? 0 : Spacing.sm)
                    .overlay(alignment: .leading) {
                        if index > 0 { Rectangle().fill(Color.wbHairline).frame(width: 1) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(stat.spoken)
                }
            }
        }
    }

    private static let valueGap: CGFloat = 2

    private func label(_ text: String) -> some View {
        Text(text).wbType(.statLabel).foregroundStyle(Color.wbSecondary)
    }

    private func value(_ text: String) -> some View {
        Text(text).wbType(.headline).foregroundStyle(Color.wbInk)
            .lineLimit(2).minimumScaleFactor(0.8)
    }
}

private extension String {
    /// "From $79" reads as "from $79" after "Tickets,".
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

/// Equal columns, the last (TICKETS) 1.2 times as wide (V6ExploreEvent line 89).
private struct ExploreStatColumns: Layout {

    private static let lastColumnWeight: CGFloat = 1.2

    private func widths(count: Int, total: CGFloat) -> [CGFloat] {
        let weights = (0..<count).map { $0 == count - 1 ? Self.lastColumnWeight : 1 }
        let sum = weights.reduce(0, +)
        return weights.map { total * $0 / sum }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? 0
        let columnWidths = widths(count: subviews.count, total: total)
        let height = zip(subviews, columnWidths).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: total, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(count: subviews.count, total: bounds.width)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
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

    // V6ExploreEvent lines 118-127
    private static let buttonHeight: CGFloat = 50
    private static let photoHeight: CGFloat = 220
    private static let rowHeight: CGFloat = 56
    private static let iconWidth: CGFloat = 20

    private var isGoing: Bool { event.myStatus == .going }

    var body: some View {
        ScrollView {
            // V6ExploreEvent: 16 above the photo, 8 above the friends row
            VStack(alignment: .leading, spacing: 0) {
                if dynamicTypeSize.isAccessibilitySize { ExploreEventStats(event: event, now: now).padding(.bottom, Spacing.xs) }
                buttons
                photo.padding(.top, Spacing.md)
                if let credit = event.photoCredit { creditCaption(credit).padding(.top, Spacing.xxs) }
                rows.padding(.top, Spacing.xs)
            }
            .padding(.horizontal, Spacing.md)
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

    // MARK: Buttons

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            if !event.isPast(now: now) {
                Button { viewModel.toggleGoing(event.id) } label: {
                    capsuleLabel(
                        isGoing ? "Going" : "I'm going", symbol: isGoing ? "checkmark.circle.fill" : "checkmark",
                        foreground: .wbPaper, background: .wbOrange
                    )
                }
                .buttonStyle(.wbPress)
                .accessibilityAddTraits(isGoing ? [.isToggle, .isSelected] : .isToggle)
            }
            if canRoute {
                Button { openDirections() } label: {
                    capsuleLabel("Directions", symbol: "location.north.fill", foreground: .wbInk, background: .wbFill)
                }
                .buttonStyle(.wbPress)
                .accessibilityHint("Opens Apple Maps")
            } else if location == .checking {
                ProgressView().accessibilityLabel("Checking venue location")
            } else if location == .unavailable {
                Button("Retry location check") { Task { await checkLocation() } }
                    .buttonStyle(.wbPill)
            }
        }
    }

    private func capsuleLabel(_ title: String, symbol: String, foreground: Color, background: Color) -> some View {
        Label(title, systemImage: symbol)
            .wbType(.headline)
            .foregroundStyle(foreground)
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: Self.buttonHeight)
            .background(Capsule().fill(background))
            .contentShape(Capsule())
    }

    private func openDirections() {
        event.mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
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
            .clipShape(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous))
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
            if !event.isPast(now: now) {
                if event.priceLabel != nil || event.ticketURL != nil { ticketsRow }
                calendarRow
            }
        }
    }

    private func friendsRow(_ text: String) -> some View {
        Button { viewModel.showFriendsGoing(event.id) } label: {
            row(showsHairline: true) {
                ExploreAvatarStack(friends: event.friendsGoing)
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
                Text("Get tickets").wbType(.importTitle).foregroundStyle(Color.wbOrangeText)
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
            .foregroundStyle(Color.wbSecondary)
            .frame(width: Self.iconWidth)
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
