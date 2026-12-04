//
//  ExploreView.swift
//  wristband
//
//  The Explore tab root (issues #154, #155): a full-bleed Apple Maps map with one `EventPin` per
//  event in the visible region, the F-SEARCH search bar and the Dates / Type filter row pinned at the top (#170:
//  the filters sit under the search bar) and the bottom panel
//  (peek, middle, full) above the tab bar. The search field and filter row are one top safe-area
//  inset, whose height never depends on the filters; the panel is an overlay above a fixed bottom
//  margin at the middle height, so the map doesn't move while the panel is dragged and Apple's logo
//  and Legal stay visible at peek and middle. While the search field is focused a card (suggestions, or the
//  typeahead once there is text) floats under the bar as an overlay; it never changes the band's height or
//  moves the camera. While the field is focused a wash covers the map and the tab bar hides; the bottom inset is kept so the camera never moves
//  (`ExploreTabBarInset`). The view ignores the keyboard's safe area (it would re-centre the map) and lifts the panel
//  above the keyboard by hand. State and fetching live in `ExploreViewModel`.
//

import MapKit
import SwiftUI
import UIKit

// MARK: - ExploreView

struct ExploreView: View {

    @State private var viewModel: ExploreViewModel
    /// Finger movement from the settled detent. `@State`, not `@GestureState`, so the release
    /// resets it and changes the detent in one animation.
    @State private var dragTranslation: CGFloat = 0
    /// The panel's on-screen height when the current drag began, so grabbing it mid-spring doesn't jump (#161).
    @State private var dragOrigin: CGFloat?
    @State private var presented = PresentedHeight()
    @State private var availableHeight: CGFloat = 0
    @State private var searchBandHeight: CGFloat = 0
    @State private var contentMaxY: CGFloat = 0
    /// How far the keyboard covers the bottom of Explore. The panel sits above it.
    @State private var keyboardLift: CGFloat = 0
    /// The keyboard's top edge in global coordinates while it is up, and the search card region's frame. Together
    /// they place the card's bottom whether Explore resizes for the keyboard or not.
    @State private var keyboardTop: CGFloat?
    @State private var searchRegion: CGRect = .zero
    /// The bottom safe-area inset last seen with the tab bar showing, and the live one. Hiding the bar must not
    /// move the map, so `ExploreTabBarInset` puts the difference back.
    @State private var stableBottomInset: CGFloat = 0
    @State private var liveBottomInset: CGFloat = 0
    @State private var probeWidth: CGFloat = 0
    @FocusState private var isSearchFocused: Bool
    @State private var showsDatePicker = false
    /// The camera when the first camera change after focusing arrived; later changes that differ are the user's.
    @State private var focusCamera: MKCoordinateRegion?
    @ScaledMetric(relativeTo: .body) private var scaledPeek: CGFloat = 96
    /// The same metric as the bar's own height, so the card's top is the bar's bottom plus the gap at every size.
    @ScaledMetric(relativeTo: .body) private var searchBarHeight: CGFloat = SearchBar.baseHeight

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    // V6Explore: the Map button's size and shadow (ink 0.3 / r18 / y6)
    private static let mapButtonHeight: CGFloat = 48
    private static let mapButtonShadowOpacity = 0.3
    private static let mapButtonShadowRadius: CGFloat = 18
    private static let mapButtonShadowY: CGFloat = 6
    private static let mapButtonScale: CGFloat = 0.8
    private static let mapButtonRingWidth: CGFloat = 2
    /// The date sheet's short detent: tall enough for the shortcuts and a six-week month on smaller phones.
    private static let dateSheetFraction: CGFloat = 0.7

    init(viewModel: ExploreViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ExploreViewModel())
    }

    #if DEBUG
    /// Focuses the search field when the view appears, so previews can show the suggestions.
    private var focusesSearchOnAppear = false

    init(viewModel: ExploreViewModel, focusesSearchOnAppear: Bool) {
        self.init(viewModel: viewModel)
        self.focusesSearchOnAppear = focusesSearchOnAppear
    }
    #endif

    private var layout: ExplorePanelLayout {
        ExplorePanelLayout(availableHeight: availableHeight, searchBandHeight: searchBandHeight, scaledPeek: scaledPeek)
    }

    private var liveHeight: CGFloat {
        let height: CGFloat
        if let dragOrigin {
            height = layout.height(fromHeight: dragOrigin, dragTranslation: dragTranslation)
        } else {
            height = layout.height(for: viewModel.panelDetent, dragTranslation: dragTranslation)
        }
        // Only with the keyboard up, so the rubber band past full still works otherwise.
        return keyboardLift > 0 ? min(height, layout.maxHeight(keyboardLift: keyboardLift)) : height
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        return ExploreMap(
            viewModel: viewModel, onSelect: { selectOnMap($0) }, onSelectCluster: { selectCluster($0) },
            onCameraChange: { cameraChangedWhileSearching(to: $0) }
        )
        .overlay { searchWash }
        // A fixed bottom margin at the middle height, not the live panel height: a changing safe area
        // makes MapKit re-centre the camera on every drag frame, so the map slid under the finger.
        // The logo and Legal sit at the middle line, so they stay visible at peek and middle.
        .safeAreaPadding(.bottom, layout.height(for: .middle))
        .safeAreaInset(edge: .top, spacing: 0) { searchBand }
        .overlay(alignment: .bottom) { panel.padding(.bottom, keyboardLift) }
        .overlay(alignment: .bottom) { mapButton }
        // An overlay under the bar, over the hidden Dates / Type row: never part of the band, so it can't change the
        // band's height or move the camera.
        .overlay(alignment: .top) { areaCapsule }
        // Last, so it draws over the band, the panel at every detent and the Map button. It is an overlay,
        // never part of the band, so it can't change the band's height or move the map.
        .overlay(alignment: .top) { searchCard }
        // Neither the map's safe area nor the overlays move with the keyboard; the panel is lifted by hand.
        .ignoresSafeArea(.keyboard)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            availableHeight = $0.height
            contentMaxY = $0.maxY
            viewModel.mapWidth = $0.width
        }
        .safeAreaPadding(.bottom, viewModel.search.hidesTabBar ? ExploreTabBarInset.compensation(stable: stableBottomInset, live: liveBottomInset) : 0)
        .background { tabBarInsetProbe }
        .toolbarVisibility(viewModel.search.hidesTabBar ? .hidden : .visible, for: .tabBar)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardTop = frame.minY
            setKeyboardLift(ExplorePanelLayout.keyboardLift(contentMaxY: contentMaxY, keyboardMinY: frame.minY))
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardTop = nil
            setKeyboardLift(0)
        }
        // The band mirrors focus to the search view model; this only resets the camera baseline.
        .onChange(of: isSearchFocused) { focusCamera = nil }
        .onChange(of: viewModel.selectedEventID) { _, selected in
            if selected != nil { isSearchFocused = false }
        }
        .onChange(of: reduceMotion, initial: true) { viewModel.reducesMotion = reduceMotion }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.refreshLocationAccess() }
        }
        .sensoryFeedback(Haptics.selection(), trigger: viewModel.selectedEventID) { _, selected in selected != nil }
        .sensoryFeedback(Haptics.going(), trigger: viewModel.goingHapticTrigger)
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showsDatePicker) { _, new in new }
        .sheet(isPresented: $showsDatePicker) {
            ExploreDatePickerSheet(viewModel: viewModel)
                .presentationDetents(dateSheetDetents)
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.wbPaper)
        }
        .wbToast($viewModel.toast)
        .navigationDestination(item: resultsPushBinding) {
            EventDetailView(event: $0, openLogOnLoad: viewModel.search.artistResults?.logOnOpen ?? false)
        }
        .navigationDestination(item: $viewModel.friendsGoingEvent) { ExploreFriendsGoingView(event: $0, repository: viewModel.repository) }
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.start() }
        #if DEBUG
        .onAppear { if focusesSearchOnAppear { isSearchFocused = true } }
        #endif
        .onDisappear { viewModel.stop() }
    }

    // MARK: Search bar

    /// Closes the keyboard when the camera moves under the user's hand. Programmatic moves (following the user
    /// on first open) can arrive while focused, so the first change only records a baseline and the keyboard
    /// closes once the camera has moved or zoomed by more than 2 percent of its span from it.
    private func cameraChangedWhileSearching(to region: MKCoordinateRegion) {
        guard isSearchFocused else { return }
        guard let base = focusCamera else {
            focusCamera = region
            return
        }
        let tolerance = 0.02
        let moved = abs(region.center.latitude - base.center.latitude) > base.span.latitudeDelta * tolerance
            || abs(region.center.longitude - base.center.longitude) > base.span.longitudeDelta * tolerance
            || abs(region.span.latitudeDelta - base.span.latitudeDelta) > base.span.latitudeDelta * tolerance
        if moved { isSearchFocused = false }
    }

    private func setKeyboardLift(_ lift: CGFloat) {
        guard lift != keyboardLift else { return }
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) { keyboardLift = lift }
    }

    private var dateSheetDetents: Set<PresentationDetent> {
        dynamicTypeSize.isAccessibilitySize ? [.large] : [.fraction(Self.dateSheetFraction), .large]
    }

    /// The map's top safe-area inset: search bar plus filter row. INVARIANT: its height is the same in every
    /// filter state and for every label (at a given text size). Any change re-centres the map, so the row
    /// uses one type token, one line and a fixed minimum height (see `ExploreFilterRow`).
    private var searchBand: some View {
        ExploreSearchBand(
            viewModel: viewModel, isFocused: $isSearchFocused,
            onOpenDates: {
                isSearchFocused = false
                showsDatePicker = true
            }
        )
        .background {
            // Covers the map under the status bar as the panel reaches full height, and behind the panel's
            // rounded top corners (hence the extra `Radius.sheet`) so no map shows at the corners.
            Color.wbPaper
                .opacity(layout.fullProgress(height: liveHeight))
                .padding(.bottom, -(ExplorePanelLayout.fullGap + 2 * Radius.sheet))
                .ignoresSafeArea(edges: .top)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchBandHeight = $0 }
    }

    /// A 35% wash over the map (not the panel) while the field is focused. It never takes hits.
    private var searchWash: some View {
        Color.wbFill.opacity(SearchBar.washOpacity)
            .ignoresSafeArea()
            .opacity(viewModel.search.showsWash ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .animation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion), value: viewModel.search.showsWash)
    }

    /// Reads the bottom safe-area inset outside the compensation padding, ignoring the keyboard.
    private var tabBarInsetProbe: some View {
        Color.clear
            .ignoresSafeArea(.keyboard)
            .onGeometryChange(for: ExploreTabBarInset.Sample.self) {
                ExploreTabBarInset.Sample(bottom: $0.safeAreaInsets.bottom, width: $0.size.width)
            } action: { sample in
                // A reading above the stable inset, at the same width, is the keyboard leaking in (the probe can't
                // fully ignore it): the tab bar and home indicator never grow on their own.
                if stableBottomInset > 0, sample.width == probeWidth, sample.bottom > stableBottomInset { return }
                stableBottomInset = ExploreTabBarInset.nextStable(
                    stable: stableBottomInset, live: sample, previousWidth: probeWidth, tabBarHidden: viewModel.search.hidesTabBar
                )
                probeWidth = sample.width
                liveBottomInset = sample.bottom
            }
    }

    // MARK: Artist results

    private var resultsPushBinding: Binding<Event?> {
        Binding(
            get: { viewModel.search.artistResults?.pushedEvent },
            set: { newValue in
                guard let results = viewModel.search.artistResults else { return }
                let wasPushed = results.pushedEvent != nil
                results.pushedEvent = newValue
                // Back from the show: refresh quietly, so a date just logged shows its ring.
                if wasPushed, newValue == nil { results.reload() }
            }
        )
    }

    @ViewBuilder
    private var areaCapsule: some View {
        if viewModel.showsAreaCapsule {
            ArtistResultsAreaCapsule(count: viewModel.outsideAreaCount) {
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) { viewModel.fitAllResultDates() }
            }
            .padding(.top, SearchCardLayout.top(barHeight: searchBarHeight))
            .transition(.opacity)
        }
    }

    // MARK: Search cards

    private var searchCardKind: Int {
        viewModel.search.showsSuggestCard ? 1 : viewModel.search.showsTypeaheadCard ? 2 : 0
    }

    /// The suggest or typeahead card, under the bar. An overlay, so it never changes the band's height.
    private var searchCard: some View {
        let top = SearchCardLayout.top(barHeight: searchBarHeight)
        let maxHeight = SearchCardLayout.maxHeight(
            cardTop: searchRegion.minY + top, regionBottom: searchRegion.maxY, keyboardTop: keyboardTop
        )
        return ZStack(alignment: .top) {
            if viewModel.search.showsSuggestCard {
                SearchSuggestCard(
                    search: viewModel.search, weekendAvailable: viewModel.weekendRange != nil, maxHeight: maxHeight,
                    onChip: { applyQuickFilter($0) }, onPickArtist: { pickArtist($0) }
                )
                .transition(.opacity)
            } else if viewModel.search.showsTypeaheadCard {
                SearchTypeaheadCard(search: viewModel.search, maxHeight: maxHeight, onPick: { pickHit($0) })
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, SearchCardLayout.sideInset)
        .padding(.top, top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion), value: searchCardKind)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { searchRegion = $0 }
    }

    /// A quick chip. Focus goes first, so `cameraChangedWhileSearching` ignores anything the filter change does.
    private func applyQuickFilter(_ chip: SearchQuickFilter) {
        isSearchFocused = false
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.applyQuickFilter(chip)
        }
    }

    private func pickArtist(_ artist: ArtistRef) {
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.search.pickArtist(artist)
        }
    }

    /// A hit row. Focus goes first, so `cameraChangedWhileSearching` ignores the programmatic camera move.
    private func pickHit(_ hit: SearchHit) {
        if hit.kind != .artist { isSearchFocused = false }
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.pickSearchHit(hit)
        }
        AccessibilityNotification.LayoutChanged().post()
    }

    // MARK: Panel

    private var panel: some View {
        ExplorePanel(
            viewModel: viewModel,
            height: liveHeight,
            onDragChanged: {
                if dragOrigin == nil {
                    isSearchFocused = false
                    dragOrigin = presented.height > 0 ? presented.height : layout.height(for: viewModel.panelDetent)
                }
                dragTranslation = $0
            },
            onDragEnded: { predictedEnd, velocity in
                let origin = dragOrigin ?? layout.height(for: viewModel.panelDetent)
                let target = layout.detent(fromHeight: origin, predictedEndTranslation: predictedEnd)
                let spring = ExplorePanelLayout.usesFlick(velocity: velocity) ? Motion.flick : Motion.standard
                let changed = target != viewModel.panelDetent
                withAnimation(Motion.resolved(spring, reduceMotion: reduceMotion)) {
                    dragTranslation = 0
                    dragOrigin = nil
                    viewModel.panelDetent = target
                }
                if changed { AccessibilityNotification.LayoutChanged().post() }
            },
            onDragCancelled: {
                guard dragTranslation != 0 || dragOrigin != nil else { return }
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                    dragTranslation = 0
                    dragOrigin = nil
                }
            },
            onSelectDetent: { setDetent($0) },
            onSelectEvent: { selectFromList($0) },
            onClose: { closeDetail() },
            onCloseStack: { closeStack() }
        )
        .modifier(PresentedHeightReader(height: liveHeight, box: presented))
    }

    /// Every detent change that isn't a drag goes through here.
    private func setDetent(_ detent: ExplorePanelDetent) {
        let changed = detent != viewModel.panelDetent
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.panelDetent = detent
        }
        if changed { AccessibilityNotification.LayoutChanged().post() }
    }

    /// A card tap. Under Reduce Motion the panel fades and `ExploreMap` jumps the camera.
    private func selectFromList(_ id: UUID) {
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.selectFromList(id)
        }
    }

    /// A pin tap (or empty-map tap with nil). MapKit writes its selection outside a transaction, so the
    /// animation and the VoiceOver notice happen here.
    private func selectOnMap(_ id: UUID?) {
        isSearchFocused = false
        let before = (viewModel.selectedEventID, viewModel.panelDetent)
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.mapSelectionChanged(to: id)
        }
        // A newly opened event takes VoiceOver focus on its title, so only leaving detail or a detent change posts.
        let selectionChanged = before.0 != viewModel.selectedEventID
        if viewModel.selectedEventID == nil ? selectionChanged : (!selectionChanged && before.1 != viewModel.panelDetent) {
            AccessibilityNotification.LayoutChanged().post()
        }
    }

    /// A cluster tap: a zoomable one flies the camera (it jumps under Reduce Motion); a stacked one opens the venue list.
    private func selectCluster(_ id: String) {
        isSearchFocused = false
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.selectCluster(id)
        }
        if viewModel.stack != nil { AccessibilityNotification.LayoutChanged().post() }
    }

    private func closeStack() {
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.closeStack()
        }
        AccessibilityNotification.LayoutChanged().post()
    }

    private func closeDetail() {
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.closeDetail()
        }
        AccessibilityNotification.LayoutChanged().post()
    }

    private func showMap() {
        let changed = viewModel.panelDetent != .middle
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.showMap()
        }
        if changed { AccessibilityNotification.LayoutChanged().post() }
    }

    // MARK: Map button

    @ViewBuilder
    private var mapButton: some View {
        if viewModel.showsMapButton {
            Button { showMap() } label: {
                Label("Map", systemImage: "map")
                    .wbType(.headline)
                    .foregroundStyle(Color.wbPaper)
                    .padding(.horizontal, Spacing.lg)
                    .frame(minHeight: Self.mapButtonHeight)
                    .background(Capsule().fill(Color.wbInk))
                    // A paper ring keeps the capsule readable over dark or ink-coloured cards.
                    .overlay(Capsule().strokeBorder(Color.wbPaper, lineWidth: Self.mapButtonRingWidth))
                    .shadow(
                        color: Color.wbInk.opacity(Self.mapButtonShadowOpacity),
                        radius: Self.mapButtonShadowRadius, y: Self.mapButtonShadowY
                    )
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("Map")
            .accessibilityHint("Shows more of the map")
            .padding(.bottom, Spacing.xl)
            .transition(reduceMotion ? .opacity : .scale(scale: Self.mapButtonScale).combined(with: .opacity))
        }
    }
}

// MARK: - ExploreMap

/// The map and its pins. A separate view so a panel drag (which redraws `ExploreView` every frame)
/// doesn't rebuild the annotations.
private struct ExploreMap: View {

    let viewModel: ExploreViewModel
    let onSelect: (UUID?) -> Void
    let onSelectCluster: (String) -> Void
    /// Every camera change, so the keyboard can close on a pan or zoom.
    let onCameraChange: (MKCoordinateRegion) -> Void
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    var body: some View {
        @Bindable var viewModel = viewModel
        let selection = Binding<ExploreMapSelection?>(
            get: { viewModel.selectedEventID.map { .event($0) } },
            set: { newValue in
                switch newValue {
                case .event(let id): onSelect(id)
                case .cluster(let id): onSelectCluster(id)
                case nil: onSelect(nil)
                }
            }
        )
        Map(position: $viewModel.position, selection: selection) {
            UserAnnotation()
            ForEach(viewModel.mapItems) { item in
                switch item {
                case .event(let event):
                    let resultShow = viewModel.search.artistResults.flatMap { results in results.show(id: event.id).map { (results.artist, $0) } }
                    let isSelected = resultShow != nil || event.id == viewModel.selectedEventID
                    Annotation(event.name, coordinate: event.coordinate, anchor: .bottom) {
                        EventPin(event: event, isSelected: isSelected, label: resultShow?.1.pinLabel())
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(resultShow.map { $0.1.pinAccessibilityLabel(artist: $0.0) } ?? event.pinAccessibilityLabel())
                            .accessibilityHint(resultShow == nil ? "Shows details" : "Opens the show")
                            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { onSelect(event.id) }
                    }
                    .annotationTitles(.hidden)
                    .tag(ExploreMapSelection.event(event.id))
                case .cluster(let cluster):
                    Annotation(cluster.title, coordinate: cluster.coordinate, anchor: .center) {
                        ClusterPin(cluster: cluster, onSelect: { onSelectCluster(cluster.id) })
                    }
                    .annotationTitles(.hidden)
                    .tag(ExploreMapSelection.cluster(cluster.id))
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange(frequency: .continuous) { onCameraChange($0.region) }
        .onMapCameraChange(frequency: .onEnd) { context in
            viewModel.cameraDidChange(to: context.region)
        }
        // Under Reduce Motion the camera jumps even when the panel fades in the same transaction.
        .transaction { if systemReduceMotion || reduceMotionOverride { $0.animation = nil } }
    }
}

// MARK: - PresentedHeight

/// Holds the panel height as it is drawn mid-animation. A plain class (not observable), so writing
/// it doesn't redraw anything.
private final class PresentedHeight {
    var height: CGFloat = 0
}

/// Changes nothing on screen. `height` is animatable, so SwiftUI feeds it the interpolated value on
/// every frame of a spring; it is copied into the box for the next drag to start from (#161).
private struct PresentedHeightReader: ViewModifier, Animatable {

    var height: CGFloat
    let box: PresentedHeight

    var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    func body(content: Content) -> some View {
        box.height = height
        return content
    }
}

// MARK: - Previews

#if DEBUG
private func previewViewModel(
    _ result: Result<[ExploreEvent], Error> = .success(ExploreFixtures.events),
    locationAccess: ExploreLocationAccess = .allowed
) -> ExploreViewModel {
    ExploreViewModel(
        repository: PreviewExploreRepository(result: result),
        geocode: { _ in nil },
        makeLocationSession: { nil }, now: { ExploreFixtures.reference }, userLocation: { nil },
        locationAccess: { locationAccess },
        searchRepository: PreviewSearchRepository(), recentSearches: SearchFixtures.previewRecents(), searchDebounce: .zero
    )
}

private func selectedPreviewViewModel() -> ExploreViewModel {
    let viewModel = previewViewModel()
    viewModel.selectedEventID = ExploreFixtures.nightFever.id
    return viewModel
}

private struct PreviewFailure: Error {}

private func detentViewModel(
    _ detent: ExplorePanelDetent, result: Result<[ExploreEvent], Error> = .success(ExploreFixtures.events)
) -> ExploreViewModel {
    let viewModel = previewViewModel(result)
    viewModel.panelDetent = detent
    return viewModel
}

/// A repository that never answers, for the loading state.
private struct HangingExploreRepository: ExploreRepository {
    func events(_ query: ExploreQuery) async throws -> [ExploreEvent] {
        try await Task.sleep(for: .seconds(3600))
        return []
    }
    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent] { [] }
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {}
    func friendsGoing(eventID: UUID) async throws -> [PersonResult] { [] }
    func myCity() async throws -> String? { nil }
}

#Preview("V6Explore · default (middle)") {
    NavigationStack { ExploreView(viewModel: previewViewModel()) }
}

#Preview("V6ExploreList · full, Concerts + Club nights") {
    let viewModel = detentViewModel(.full)
    viewModel.toggleCategory(.concert)
    viewModel.toggleCategory(.club)
    return NavigationStack { ExploreView(viewModel: viewModel) }
}

#Preview("Explore · filters narrowed (weekend + 2 types)") {
    let viewModel = previewViewModel()
    viewModel.setDates(viewModel.weekendRange)
    viewModel.toggleCategory(.concert)
    viewModel.toggleCategory(.club)
    return NavigationStack { ExploreView(viewModel: viewModel) }
}

#Preview("V6ExploreEvent · selected") {
    NavigationStack { ExploreView(viewModel: selectedPreviewViewModel()) }
}

#Preview("Explore · detail · going") {
    var event = ExploreFixtures.nightFever
    event.myStatus = .going
    let viewModel = ExploreViewModel(
        repository: PreviewExploreRepository(result: .success([event])),
        geocode: { _ in nil }, makeLocationSession: { nil }, now: { ExploreFixtures.reference }, userLocation: { nil },
        locationAccess: { .allowed }
    )
    viewModel.selectedEventID = event.id
    return NavigationStack { ExploreView(viewModel: viewModel) }
}

#Preview("Explore · detail · peek") {
    let viewModel = selectedPreviewViewModel()
    viewModel.panelDetent = .peek
    return NavigationStack { ExploreView(viewModel: viewModel) }
}

#Preview("Explore · detail · AX5") {
    NavigationStack { ExploreView(viewModel: selectedPreviewViewModel()) }
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Explore · detail · Reduce Motion") {
    NavigationStack { ExploreView(viewModel: selectedPreviewViewModel()) }
        .environment(\.wbReduceMotion, true)
}

#Preview("Explore · location off") {
    NavigationStack { ExploreView(viewModel: previewViewModel(locationAccess: .denied)) }
}

#Preview("Explore · venue list (stacked)") {
    let viewModel = previewViewModel()
    return NavigationStack { ExploreView(viewModel: viewModel) }
        .task {
            // The Rogers Place pair is a stacked cluster at city zoom.
            viewModel.mapWidth = 393
            viewModel.cameraDidChange(to: ExploreViewModel.edmontonRegion)
            await viewModel.refetchTask?.value
            for case .cluster(let cluster) in viewModel.mapItems where cluster.isStacked {
                viewModel.selectCluster(cluster.id)
                break
            }
        }
}

#Preview("Explore · location off · AX3") {
    NavigationStack { ExploreView(viewModel: previewViewModel(locationAccess: .denied)) }
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Explore · peek") {
    NavigationStack { ExploreView(viewModel: detentViewModel(.peek)) }
}

#Preview("Explore · loading") {
    NavigationStack {
        ExploreView(viewModel: ExploreViewModel(
            repository: HangingExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, now: { ExploreFixtures.reference }, userLocation: { nil },
            locationAccess: { .allowed }
        ))
    }
}

#Preview("Search · suggest") {
    NavigationStack { ExploreView(viewModel: previewViewModel(), focusesSearchOnAppear: true) }
}

#Preview("Search · typing “dan”") {
    let viewModel = previewViewModel()
    viewModel.search.query = "dan"
    return NavigationStack { ExploreView(viewModel: viewModel, focusesSearchOnAppear: true) }
}

#Preview("Search · typing · no matches") {
    let viewModel = previewViewModel()
    viewModel.search.query = "zzz"
    return NavigationStack { ExploreView(viewModel: viewModel, focusesSearchOnAppear: true) }
}

/// Results for Daniel Caesar with the camera on Edmonton, as the reference shows them.
private func resultsViewModel(
    searchRepository: any SearchRepository = PreviewSearchRepository(), configure: @escaping @MainActor (ArtistResultsViewModel) -> Void = { _ in }
) -> (ExploreViewModel, @MainActor () async -> Void) {
    let viewModel = ExploreViewModel(
        repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil },
        now: { ExploreFixtures.reference }, userLocation: { nil }, locationAccess: { .allowed },
        searchRepository: searchRepository, recentSearches: SearchFixtures.previewRecents(), searchDebounce: .zero
    )
    let settle: @MainActor () async -> Void = {
        viewModel.mapWidth = 393
        viewModel.cameraDidChange(to: ExploreViewModel.edmontonRegion)
        viewModel.search.pickArtist(SearchFixtures.danielCaesar)
        await viewModel.resultsTask?.value
        if let results = viewModel.search.artistResults { configure(results) }
    }
    return (viewModel, settle)
}

#Preview("Search · results (Daniel Caesar)") {
    let (viewModel, settle) = resultsViewModel()
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
}

#Preview("Search · results · Upcoming empty") {
    let (viewModel, settle) = resultsViewModel(configure: { $0.period = .upcoming })
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
}

#Preview("Search · results · Near me empty") {
    let (viewModel, settle) = resultsViewModel(
        searchRepository: FixedShowsSearchRepository(shows: SearchFixtures.danielCaesarShowsFarAway), configure: { $0.nearMe = true }
    )
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
}

#Preview("Search · results · loading") {
    let (viewModel, settle) = resultsViewModel(searchRepository: HangingSearchRepository())
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
}

#Preview("Search · results · failed") {
    let (viewModel, settle) = resultsViewModel(searchRepository: FailingSearchRepository())
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
}

#Preview("Search · results · AX3") {
    let (viewModel, settle) = resultsViewModel()
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Search · results · Reduce Motion") {
    let (viewModel, settle) = resultsViewModel()
    return NavigationStack { ExploreView(viewModel: viewModel) }.task { await settle() }
        .environment(\.wbReduceMotion, true)
}

#Preview("Search · suggest · tab bar hidden") {
    TabView {
        Tab("Explore", systemImage: "map") {
            NavigationStack { ExploreView(viewModel: previewViewModel(), focusesSearchOnAppear: true) }
        }
        Tab("Feed", systemImage: "list.bullet") { Color.wbPaper }
    }
}

#Preview("Search · typing · AX3") {
    let viewModel = previewViewModel()
    viewModel.search.query = "dan"
    return NavigationStack { ExploreView(viewModel: viewModel, focusesSearchOnAppear: true) }
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Explore · empty") {
    NavigationStack { ExploreView(viewModel: previewViewModel(.success([]))) }
}

#Preview("Explore · failed") {
    NavigationStack { ExploreView(viewModel: previewViewModel(.failure(PreviewFailure()))) }
}

#Preview("Explore · AX5") {
    NavigationStack { ExploreView(viewModel: detentViewModel(.full)) }
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Explore · Reduce Motion") {
    NavigationStack { ExploreView(viewModel: previewViewModel()) }
        .environment(\.wbReduceMotion, true)
}
#endif
