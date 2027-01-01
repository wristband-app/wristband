//
//  ExplorePanel.swift
//  wristband
//
//  The Explore bottom panel (issue #155): drag handle, header (count + sort) and
//  the event cards, with skeleton, empty and failed states. It only draws at the height it is
//  given; `ExploreView` owns the drag offset and the detent animation.
//  Source: docs/design/explore/V6Explore.dc.html (sheet, header, cards).
//

import SwiftUI

struct ExplorePanel: View {

    let viewModel: ExploreViewModel
    /// The live height, from the tab bar's top edge up.
    let height: CGFloat
    let onDragChanged: (CGFloat) -> Void
    /// Predicted end translation and release velocity (both vertical, in points).
    let onDragEnded: (CGFloat, CGFloat) -> Void
    /// The drag stopped without `onEnded` (interruption, backgrounding).
    let onDragCancelled: () -> Void
    let onSelectDetent: (ExplorePanelDetent) -> Void
    let onSelectEvent: (UUID) -> Void
    /// The × button; `ExploreView` animates it.
    let onClose: () -> Void
    /// The venue list's × button.
    let onCloseStack: () -> Void

    // V6Explore sheetStyle: top shadow ink 0.14 / r24 / y -4; handle 36x5 in a 20pt strip (line 70)
    private static let shadowOpacity = 0.14
    private static let shadowRadius: CGFloat = 24
    private static let shadowY: CGFloat = -4
    private static let handleSize = CGSize(width: 36, height: 5)
    private static let handleStripHeight: CGFloat = 20
    private static let cardGap = Spacing.md
    private static let skeletonCount = 4
    // shortcut: assumes tab bar + home indicator < 200pt; measure it if a taller bar ever ships
    private static let tabBarOverhang: CGFloat = 200
    private static let scrollTopID = "explore-panel-top"

    @Environment(AuthStore.self) private var auth: AuthStore?
    @State private var showPicks = true

    private var pickRequest: ExplorePickRequest? {
        viewModel.pickRequest(for: auth?.currentUserID)
    }

    @GestureState private var isDragging = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isPeek: Bool { viewModel.panelDetent == .peek }

    private var scrollsArtistName: Bool {
        isPeek && dynamicTypeSize.isAccessibilitySize && viewModel.search.artistResults != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            dragZone
            Group {
                if let results = viewModel.search.artistResults {
                    if scrollsArtistName {
                        ScrollView {
                            Button { onSelectDetent(.middle) } label: {
                                Text(results.artist.name)
                                    .wbType(.title)
                                    .foregroundStyle(Color.wbInk)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                                    .padding(.horizontal, Spacing.lg)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Expands artist results")
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    } else {
                        // A new artist starts at the top, on the artist.
                        ArtistResultsList(results: results, isScrollDisabled: isPeek).id(ObjectIdentifier(results))
                    }
                } else if let event = viewModel.selectedEvent {
                    ExploreEventDetailBody(event: event, now: viewModel.currentDate, viewModel: viewModel).id(event.id)
                } else {
                    list
                }
            }
            .opacity(isPeek && !scrollsArtistName ? 0 : 1)
            .accessibilityHidden(isPeek && !scrollsArtistName)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .clipShape(panelShape)
        // Paper runs on down behind the tab bar so no map shows around it. The panel's frame
        // ends at the tab bar's top edge, so the fill overshoots by more than the tab bar's height.
        .background(alignment: .top) {
            panelShape.fill(Color.wbPaper)
                .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
                .frame(height: height + Self.tabBarOverhang)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityTitle)
        // On the panel so it fires on the change to failed, not on appearing as failed.
        .onChange(of: viewModel.status) { _, new in
            if new == .failed { AccessibilityNotification.Announcement("Couldn't load shows").post() }
        }
    }

    private var accessibilityTitle: String {
        if viewModel.search.artistResults != nil { return "Search results" }
        if viewModel.selectedEvent != nil { return "Event details" }
        return viewModel.stack == nil ? "Events in this area" : "Events at this venue"
    }

    private var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet, style: .continuous)
    }

    // MARK: Drag zone

    private var dragZone: some View {
        VStack(spacing: 0) {
            handle
            if let results = viewModel.search.artistResults {
                if isPeek && !scrollsArtistName {
                    Text(results.artist.name)
                        .wbType(.title)
                        .foregroundStyle(Color.wbInk)
                        .lineLimit(1)
                        .padding(.horizontal, Spacing.lg)
                        .accessibilityAddTraits(.isHeader)
                }
            } else if let event = viewModel.selectedEvent {
                ExploreEventDetailHeader(event: event, now: viewModel.currentDate, onClose: onClose).id(event.id)
            } else if let stack = viewModel.stack {
                stackHeader(stack)
            } else {
                header
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if isPeek { onSelectDetent(.middle) } }
        .gesture(
            DragGesture(coordinateSpace: .global)
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { onDragChanged($0.translation.height) }
                .onEnded { onDragEnded($0.predictedEndTranslation.height, $0.velocity.height) }
        )
        // `onEnded` doesn't run when the system cancels the gesture; the flag still resets.
        .onChange(of: isDragging) { _, dragging in
            if !dragging { onDragCancelled() }
        }
    }

    private var handle: some View {
        Capsule()
            .fill(Color.wbGrabber)
            .frame(width: Self.handleSize.width, height: Self.handleSize.height)
            .frame(maxWidth: .infinity, minHeight: Self.handleStripHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.search.artistResults == nil ? "Event list" : "Results list")
            .accessibilityValue(detentDescription)
            .accessibilityAdjustableAction { direction in
                let details = ExplorePanelDetent.allCases
                guard let index = details.firstIndex(of: viewModel.panelDetent) else { return }
                switch direction {
                case .increment: if index + 1 < details.count { onSelectDetent(details[index + 1]) }
                case .decrement: if index > 0 { onSelectDetent(details[index - 1]) }
                @unknown default: break
                }
            }
    }

    private var detentDescription: String {
        switch viewModel.panelDetent {
        case .peek: "Collapsed"
        case .middle: "Half height"
        case .full: "Full height"
        }
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            HStack(spacing: Spacing.xs) {
                Text(viewModel.countText)
                    .wbType(.profileName)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Color.wbInk)
                    .contentTransition(.numericText())
                    .wbAnimation(Motion.standard, value: viewModel.countText)
                    .wbSkeletonPulse(viewModel.isRefreshing)
                    .accessibilityValue(viewModel.isRefreshing ? "Refreshing" : "")
                    .accessibilityAddTraits(.isHeader)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.xs) }
            sortMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: Spacing.touchTarget)
    }

    /// The venue list's title and ×. The title wraps at accessibility sizes.
    private func stackHeader(_ stack: ExploreStack) -> some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Text(stack.title)
                .wbType(.profileName)
                .foregroundStyle(Color.wbInk)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            ExploreCloseButton(hint: "Back to all events", action: onCloseStack)
        }
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: Spacing.touchTarget)
    }

    private var sortMenu: some View {
        let sort = viewModel.filters.sort
        return Menu {
            if let picks = viewModel.picks, picks.request == pickRequest, !picks.matches.isEmpty {
                Toggle("Show picks first", isOn: $showPicks)
            }
            Picker("Sort", selection: Binding(get: { sort }, set: {
                showPicks = false
                viewModel.setSort($0)
            })) {
                ForEach(ExploreSort.allCases, id: \.self) { option in
                    if option == .closest && !viewModel.hasUserLocation {
                        // Without a location the server can't order by distance.
                        VStack {
                            Text(option.title)
                            Text("Turns on with location")
                        }
                        .disabled(true)
                    } else {
                        Text(option.title)
                    }
                }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Text(sort.title)
                Image(systemName: "chevron.down").accessibilityHidden(true)
            }
            .wbType(.exploreSort)
            .foregroundStyle(Color.wbInkMuted)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Sort")
        .accessibilityValue(sort.title)
    }

    // MARK: List

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id(Self.scrollTopID)
                    LazyVStack(spacing: Self.cardGap) { listContent }
                        .padding(.top, Spacing.sm)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.md)
            }
            .task(id: pickRequest) { [request = pickRequest] in
                await viewModel.loadPicks(request)
            }
            .scrollDisabled(isPeek)
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: viewModel.filters) { proxy.scrollTo(Self.scrollTopID, anchor: .top) }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if viewModel.showsLocationRow {
            ExploreLocationRow(viewModel: viewModel)
        }
        if viewModel.status == .failed { failedRow }
        switch viewModel.status {
        case .loading:
            ForEach(0..<Self.skeletonCount, id: \.self) { _ in ExploreEventCardSkeleton() }
        case .empty:
            emptyBlock
        case .none, .failed:
            let events = viewModel.listEvents
            let sections = (showPicks || viewModel.isFilteringForYou) ? viewModel.picks?.sections(for: pickRequest, events: events) : nil
            if let featured = sections?.featured, !featured.isEmpty {
                // The header already says "N picks for you" while the chip is on.
                if !viewModel.isFilteringForYou { sectionTitle("For you") }
                ForEach(featured) { pick in
                    if let event = events.first(where: { $0.id == pick.id }) {
                        card(event)
                    }
                }
                if viewModel.isFilteringForYou {
                    if let restCount = sections?.rest.count, restCount > 0 {
                        Button {
                            viewModel.setForYouOnly(false)
                        } label: {
                            Text("Show all \(events.count) shows")
                                .wbType(.pillLabel)
                                .foregroundStyle(Color.wbInk)
                                .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                                .background(
                                    Capsule()
                                        .fill(Color.wbFill)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    if sections?.rest.isEmpty == false { sectionTitle("More around here") }
                    ForEach(sections?.rest ?? []) { event in card(event) }
                }
            } else {
                ForEach(events) { event in card(event) }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private func card(_ event: ExploreEvent) -> some View {
        ExploreEventCard(
            event: event, now: viewModel.currentDate,
            onSelect: { onSelectEvent(event.id) },
            onToggleSaved: { viewModel.toggleSaved(event.id) },
            onToggleInterested: { viewModel.toggleInterested(event.id) }
        )
    }

    private var emptyBlock: some View {
        VStack(spacing: Spacing.xs) {
            Text(viewModel.emptyTitle)
                .wbType(.exploreCardTitle)
                .foregroundStyle(Color.wbInk)
            Text(viewModel.emptyMessage)
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxl)
        .padding(.horizontal, Spacing.xs)
    }

    private var failedRow: some View {
        HStack(spacing: Spacing.sm) {
            if !viewModel.events.isEmpty {
                Text("Couldn't load shows")
                    .wbType(.importTitle)
                    .foregroundStyle(Color.wbInk)
            }
            Button("Retry") { viewModel.retry() }
                .buttonStyle(.wbPill)
                .accessibilityLabel("Retry loading events")
        }
        .frame(maxWidth: .infinity, alignment: viewModel.events.isEmpty ? .center : .leading)
    }
}

// MARK: - ExploreLocationRow

/// Shown first in the list while location is off. Requests access or opens Settings after denial.
private struct ExploreLocationRow: View {
    let viewModel: ExploreViewModel

    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if viewModel.locationAccess == .notDetermined { viewModel.requestLocation() }
            else if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "location")
                    .wbType(.controlLabel)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Turn on location")
                        .wbType(.exploreRow)
                        .foregroundStyle(Color.wbInk)
                    Text("See distances and what's on near you")
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                }
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.md)
            .frame(minHeight: Spacing.touchTarget)
            .background(Color.wbFill, in: .rect(cornerRadius: Radius.sheet, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityHint(viewModel.locationAccess == .denied ? "Opens Settings" : "Asks iOS for location access")
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Panel · detail, middle") {
    let model = ExploreViewModel(
        repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, now: { ExploreFixtures.reference }, userLocation: { nil },
        locationAccess: { .allowed }
    )
    ExplorePanel(
        viewModel: model, height: 420, onDragChanged: { _ in }, onDragEnded: { _, _ in }, onDragCancelled: {},
        onSelectDetent: { _ in }, onSelectEvent: { _ in }, onClose: {}, onCloseStack: {}
    )
    .frame(maxHeight: .infinity, alignment: .bottom)
    .background(Color.wbFill)
    .task {
        model.cameraDidChange(to: ExploreViewModel.edmontonRegion)
        await model.refetchTask?.value
        model.selectedEventID = ExploreFixtures.nightFever.id
    }
}

#Preview("Panel · middle") {
    let model = ExploreViewModel(
        repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, now: { ExploreFixtures.reference }, userLocation: { nil },
        locationAccess: { .allowed }
    )
    ExplorePanel(
        viewModel: model, height: 420, onDragChanged: { _ in }, onDragEnded: { _, _ in }, onDragCancelled: {},
        onSelectDetent: { _ in }, onSelectEvent: { _ in }, onClose: {}, onCloseStack: {}
    )
    .frame(maxHeight: .infinity, alignment: .bottom)
    .background(Color.wbFill)
    .task { model.cameraDidChange(to: ExploreViewModel.edmontonRegion) }
}
#endif
