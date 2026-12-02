//
//  ExploreView.swift
//  wristband
//
//  The Explore tab root (issue #154): a full-bleed Apple Maps map with one `EventPin` per upcoming
//  event in the visible region. The tab bar stays visible. Apple's locate and compass controls
//  and the logo/Legal link keep their default places. State and fetching live in `ExploreViewModel`.
//

import MapKit
import SwiftUI

// MARK: - ExploreView

struct ExploreView: View {

    @State private var viewModel: ExploreViewModel

    init(viewModel: ExploreViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ExploreViewModel())
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        Map(position: $viewModel.position, selection: $viewModel.selectedEventID) {
            UserAnnotation()
            ForEach(viewModel.pins) { event in
                let isSelected = event.id == viewModel.selectedEventID
                Annotation(event.name, coordinate: event.coordinate, anchor: .bottom) {
                    EventPin(event: event, isSelected: isSelected)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(event.pinAccessibilityLabel())
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { viewModel.select(event.id) }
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
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            ExploreStatusPill(status: viewModel.status, retry: viewModel.retry)
                .padding(.top, Spacing.xs)
        }
        .sensoryFeedback(Haptics.selection(), trigger: viewModel.selectedEventID) { _, selected in selected != nil }
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.start() }
        .onDisappear { viewModel.stop() }
    }
}

// MARK: - ExploreStatusPill

/// Loading, empty and failed states as a small capsule under the top safe area.
private struct ExploreStatusPill: View {

    let status: ExploreViewModel.Status
    let retry: () -> Void

    // Same label shadow as EventPin (ink 0.18 / r3 / y2).
    private static let shadowOpacity = 0.18
    private static let shadowRadius: CGFloat = 3
    private static let shadowY: CGFloat = 2

    var body: some View {
        pill
            // On the pill's parent so it fires on the change to failed, not on appearing as failed.
            .onChange(of: status) { _, new in
                if new == .failed {
                    AccessibilityNotification.Announcement("Couldn't load events").post()
                }
            }
    }

    @ViewBuilder
    private var pill: some View {
        if status != .none {
            HStack(spacing: Spacing.xs) {
                switch status {
                case .loading:
                    ProgressView()
                    Text("Finding events…")
                case .empty:
                    Text("No events here yet")
                case .failed:
                    Text("Couldn't load events")
                    Button("Retry", action: retry)
                        .wbType(.pillLabel)
                        .frame(minHeight: Spacing.touchTarget)
                        .accessibilityLabel("Retry loading events")
                case .none:
                    EmptyView()
                }
            }
            .wbType(.meta)
            .foregroundStyle(Color.wbInk)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .background(Color.wbPaper, in: Capsule())
            .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
            .accessibilityElement(children: .contain)
        }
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
        makeLocationSession: { nil }
    )
}

private func selectedPreviewViewModel() -> ExploreViewModel {
    let viewModel = previewViewModel()
    viewModel.select(ExploreFixtures.nightFever.id)
    return viewModel
}

private struct PreviewFailure: Error {}

#Preview("Explore") {
    NavigationStack { ExploreView(viewModel: previewViewModel()) }
}

#Preview("Explore · selected") {
    NavigationStack { ExploreView(viewModel: selectedPreviewViewModel()) }
}

#Preview("Explore · empty") {
    NavigationStack { ExploreView(viewModel: previewViewModel(.success([]))) }
}

#Preview("Explore · failed") {
    NavigationStack { ExploreView(viewModel: previewViewModel(.failure(PreviewFailure()))) }
}
#endif
