//
//  ExplorePanel.swift
//  wristband
//
//  The Explore bottom panel (issue #155): drag handle, header (count + sort), filter chips and
//  the event cards, with skeleton, empty and failed states. It only draws at the height it is
//  given; `ExploreView` owns the drag offset and the detent animation.
//  Source: docs/design/explore/V6Explore.dc.html (sheet, header, chip row, cards).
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

    // V6Explore sheetStyle: top shadow ink 0.14 / r24 / y -4; handle 36x5 in a 20pt strip (line 70)
    private static let shadowOpacity = 0.14
    private static let shadowRadius: CGFloat = 24
    private static let shadowY: CGFloat = -4
    private static let handleSize = CGSize(width: 36, height: 5)
    private static let handleStripHeight: CGFloat = 20
    private static let cardGap = Spacing.xl
    private static let skeletonCount = 2
    // shortcut: assumes tab bar + home indicator < 200pt; measure it if a taller bar ever ships
    private static let tabBarOverhang: CGFloat = 200
    private static let scrollTopID = "explore-panel-top"

    @GestureState private var isDragging = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isPeek: Bool { viewModel.panelDetent == .peek }

    var body: some View {
        VStack(spacing: 0) {
            dragZone
            Group {
                if let event = viewModel.selectedEvent {
                    ExploreEventDetailBody(event: event, viewModel: viewModel).id(event.id)
                } else {
                    list
                }
            }
            .opacity(isPeek ? 0 : 1)
            .accessibilityHidden(isPeek)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .clipShape(panelShape)
        // Paper runs on down behind the floating tab bar so no map shows around it. A safe-area inset
        // can't extend its own background, so the fill overshoots by more than the tab bar's height.
        .background(alignment: .top) {
            panelShape.fill(Color.wbPaper)
                .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
                .frame(height: height + Self.tabBarOverhang)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(viewModel.selectedEvent == nil ? "Events in this area" : "Event details")
        // On the panel so it fires on the change to failed, not on appearing as failed.
        .onChange(of: viewModel.status) { _, new in
            if new == .failed { AccessibilityNotification.Announcement("Couldn't load events").post() }
        }
    }

    private var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet, style: .continuous)
    }

    // MARK: Drag zone

    private var dragZone: some View {
        VStack(spacing: 0) {
            handle
            if let event = viewModel.selectedEvent {
                ExploreEventDetailHeader(event: event, onClose: onClose).id(event.id)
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
            .accessibilityLabel("Event list")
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
                    .wbType(.importTitle)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
                if viewModel.isRefreshing {
                    ProgressView().accessibilityLabel("Refreshing")
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.xs) }
            sortMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: Spacing.touchTarget)
    }

    private var sortMenu: some View {
        let sort = viewModel.filters.sort
        return Menu {
            Picker("Sort", selection: Binding(get: { sort }, set: { viewModel.setSort($0) })) {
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
        VStack(spacing: 0) {
            ExploreFilterBar(viewModel: viewModel)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0).id(Self.scrollTopID)
                        LazyVStack(spacing: Self.cardGap) { listContent }
                            .padding(.top, Spacing.sm)
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.bottom, Spacing.md)
                }
                .scrollDisabled(isPeek)
                .onChange(of: viewModel.filters) { proxy.scrollTo(Self.scrollTopID, anchor: .top) }
            }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if viewModel.status == .failed { failedRow }
        switch viewModel.status {
        case .loading:
            ForEach(0..<Self.skeletonCount, id: \.self) { _ in ExploreEventCardSkeleton() }
        case .empty:
            emptyBlock
        case .none, .failed:
            ForEach(viewModel.events) { event in
                ExploreEventCard(
                    event: event,
                    onSelect: { onSelectEvent(event.id) },
                    onToggleSaved: { viewModel.toggleSaved(event.id) },
                    onToggleInterested: { viewModel.toggleInterested(event.id) }
                )
            }
        }
    }

    private var emptyBlock: some View {
        VStack(spacing: Spacing.xs) {
            Text("No events here yet")
                .wbType(.exploreCardTitle)
                .foregroundStyle(Color.wbInk)
            Text("Try another filter, or zoom out on the map.")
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
                Text("Couldn't load events")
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

// MARK: - Previews

#if DEBUG
#Preview("Panel · detail, middle") {
    let model = ExploreViewModel(
        repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, userLocation: { nil }
    )
    ExplorePanel(
        viewModel: model, height: 420, onDragChanged: { _ in }, onDragEnded: { _, _ in }, onDragCancelled: {},
        onSelectDetent: { _ in }, onSelectEvent: { _ in }, onClose: {}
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
        repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, userLocation: { nil }
    )
    ExplorePanel(
        viewModel: model, height: 420, onDragChanged: { _ in }, onDragEnded: { _, _ in }, onDragCancelled: {},
        onSelectDetent: { _ in }, onSelectEvent: { _ in }, onClose: {}
    )
    .frame(maxHeight: .infinity, alignment: .bottom)
    .background(Color.wbFill)
    .task { model.cameraDidChange(to: ExploreViewModel.edmontonRegion) }
}
#endif
