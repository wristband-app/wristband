//
//  ExploreView.swift
//  wristband
//
//  The Explore tab root (issues #154, #155): a full-bleed Apple Maps map with one `EventPin` per
//  event in the visible region, a search bar pinned at the top and the bottom panel (peek, middle,
//  full) above the tab bar. Both are safe-area insets on the map, so Apple's logo, Legal and the
//  locate / compass controls stay clear of them. State and fetching live in `ExploreViewModel`.
//

import MapKit
import SwiftUI

// MARK: - ExploreView

struct ExploreView: View {

    @State private var viewModel: ExploreViewModel
    /// Finger movement from the settled detent. `@State`, not `@GestureState`, so the release
    /// resets it and changes the detent in one animation.
    @State private var dragTranslation: CGFloat = 0
    @State private var availableHeight: CGFloat = 0
    @State private var searchBandHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var scaledPeek: CGFloat = 96

    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    // V6Explore: the Map button's size and shadow (ink 0.3 / r18 / y6)
    private static let mapButtonHeight: CGFloat = 48
    private static let mapButtonShadowOpacity = 0.3
    private static let mapButtonShadowRadius: CGFloat = 18
    private static let mapButtonShadowY: CGFloat = 6
    private static let mapButtonScale: CGFloat = 0.8
    private static let mapButtonRingWidth: CGFloat = 2

    init(viewModel: ExploreViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ExploreViewModel())
    }

    private var layout: ExplorePanelLayout {
        ExplorePanelLayout(availableHeight: availableHeight, searchBandHeight: searchBandHeight, scaledPeek: scaledPeek)
    }

    private var liveHeight: CGFloat {
        layout.height(for: viewModel.panelDetent, dragTranslation: dragTranslation)
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        return ExploreMap(viewModel: viewModel, onSelect: { selectOnMap($0) })
        // The map's own safe area follows the live panel height, so MapKit keeps its logo and Legal
        // just above the panel and its controls below the search bar.
        .safeAreaInset(edge: .top, spacing: 0) { searchBand }
        .safeAreaInset(edge: .bottom, spacing: 0) { panel }
        .overlay(alignment: .bottom) { mapButton }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { availableHeight = $0 }
        .sensoryFeedback(Haptics.selection(), trigger: viewModel.selectedEventID) { _, selected in selected != nil }
        .sensoryFeedback(Haptics.going(), trigger: viewModel.goingHapticTrigger)
        .wbToast($viewModel.toast)
        .navigationDestination(item: $viewModel.friendsGoingEvent) { ExploreFriendsGoingView(event: $0, repository: viewModel.repository) }
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    // MARK: Search bar

    private var searchBand: some View {
        ExploreSearchBar { shell?.isSearchPresented = true }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xs)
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

    // MARK: Panel

    private var panel: some View {
        ExplorePanel(
            viewModel: viewModel,
            height: liveHeight,
            onDragChanged: { dragTranslation = $0 },
            onDragEnded: { predictedEnd, velocity in
                let target = layout.detent(from: viewModel.panelDetent, predictedEndTranslation: predictedEnd)
                let spring = ExplorePanelLayout.usesFlick(velocity: velocity) ? Motion.flick : Motion.standard
                let changed = target != viewModel.panelDetent
                withAnimation(Motion.resolved(spring, reduceMotion: reduceMotion)) {
                    dragTranslation = 0
                    viewModel.panelDetent = target
                }
                if changed { AccessibilityNotification.LayoutChanged().post() }
            },
            onDragCancelled: {
                guard dragTranslation != 0 else { return }
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) { dragTranslation = 0 }
            },
            onSelectDetent: { setDetent($0) },
            onSelectEvent: { selectFromList($0) },
            onClose: { closeDetail() }
        )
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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    var body: some View {
        @Bindable var viewModel = viewModel
        let selection = Binding(get: { viewModel.selectedEventID }, set: { onSelect($0) })
        Map(position: $viewModel.position, selection: selection) {
            UserAnnotation()
            ForEach(viewModel.pins) { event in
                let isSelected = event.id == viewModel.selectedEventID
                Annotation(event.name, coordinate: event.coordinate, anchor: .bottom) {
                    EventPin(event: event, isSelected: isSelected)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(event.pinAccessibilityLabel())
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { onSelect(event.id) }
                }
                .annotationTitles(.hidden)
                .tag(event.id)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            viewModel.cameraDidChange(to: context.region)
        }
        // Under Reduce Motion the camera jumps even when the panel fades in the same transaction.
        .transaction { if systemReduceMotion || reduceMotionOverride { $0.animation = nil } }
    }
}

// MARK: - Previews

#if DEBUG
private func previewViewModel(
    _ result: Result<[ExploreEvent], Error> = .success(ExploreFixtures.events)
) -> ExploreViewModel {
    ExploreViewModel(
        repository: PreviewExploreRepository(result: result),
        geocode: { _ in nil },
        makeLocationSession: { nil }, userLocation: { nil }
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
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {}
    func friendsGoing(eventID: UUID) async throws -> [PersonResult] { [] }
    func myCity() async throws -> String? { nil }
}

#Preview("Explore · middle") {
    NavigationStack { ExploreView(viewModel: previewViewModel()) }
}

#Preview("Explore · full, Concerts + Club nights") {
    let viewModel = detentViewModel(.full)
    viewModel.toggleCategory(.concert)
    viewModel.toggleCategory(.club)
    return NavigationStack { ExploreView(viewModel: viewModel) }
}

#Preview("Explore · V6ExploreEvent (detail)") {
    NavigationStack { ExploreView(viewModel: selectedPreviewViewModel()) }
}

#Preview("Explore · detail · going") {
    var event = ExploreFixtures.nightFever
    event.myStatus = .going
    let viewModel = ExploreViewModel(
        repository: PreviewExploreRepository(result: .success([event])),
        geocode: { _ in nil }, makeLocationSession: { nil }, userLocation: { nil }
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

#Preview("Explore · peek") {
    NavigationStack { ExploreView(viewModel: detentViewModel(.peek)) }
}

#Preview("Explore · loading") {
    NavigationStack {
        ExploreView(viewModel: ExploreViewModel(
            repository: HangingExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, userLocation: { nil }
        ))
    }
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
