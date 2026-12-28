//
//  ReadyStepView.swift
//  wristband
//
//  The last step: tap the shows you were at and watch them stack (design/v8/Ready.dc.html).
//  They are collected without a score; you rate them later from your stack.
//  The getting started steps on Stack open it again the next day with more shows.
//

import SwiftUI

struct ReadyStepView: View {

    private static let contentBottomPadding: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @State private var viewModel: ReadyStepViewModel
    private let onBack: () -> Void
    /// Passes how many wristbands were collected.
    private let onDone: (Int) -> Void
    /// Nil outside onboarding, where Back becomes Close and there is no search.
    private let onSearch: (() -> Void)?

    init(onBack: @escaping () -> Void, onDone: @escaping (Int) -> Void, onSearch: @escaping () -> Void) {
        _viewModel = State(initialValue: ReadyStepViewModel(reader: SupabaseReadyEventsReader.live))
        self.onBack = onBack
        self.onDone = onDone
        self.onSearch = onSearch
    }

    /// Outside onboarding, with shows that are already loaded.
    init(events: [Event], onClose: @escaping () -> Void, onDone: @escaping (Int) -> Void) {
        _viewModel = State(initialValue: ReadyStepViewModel(reader: SupabaseReadyEventsReader.live, events: events))
        onBack = onClose
        self.onDone = onDone
        onSearch = nil
    }

#if DEBUG
    init(viewModel: ReadyStepViewModel) {
        _viewModel = State(initialValue: viewModel)
        onBack = {}
        onDone = { _ in }
        onSearch = {}
    }
#endif

    private var isEmpty: Bool { viewModel.phase == .loaded([]) }

    var body: some View {
        VStack(spacing: 0) {
            if onSearch != nil {
                OnboardingTopBar(current: OnboardingStep.ready.progressPosition, isLocked: viewModel.isCollecting, onBack: onBack)
            } else {
                WBCircleButton("Close", systemImage: "xmark", action: onBack)
                    .disabled(viewModel.isCollecting)
                    .frame(maxWidth: .infinity, minHeight: Spacing.topBar, alignment: .leading)
                    .padding(.horizontal, Spacing.lg)
            }
            ScrollView {
                VStack(spacing: Spacing.md) {
                    OnboardingTitle(
                        title: isEmpty ? "You're in" : "Been to any of these?",
                        subtitle: isEmpty ? "Search for the last show you went to and log it."
                            : "Tap the ones you saw. You can rate them later."
                    )
                    tower
                    list
                    if let onSearch {
                        Button("Search for a different show", systemImage: "magnifyingglass") {
                            viewModel.startChecklist()
                            onSearch()
                        }
                        .buttonStyle(.wbTextInk)
                        .disabled(viewModel.isCollecting)
                        .accessibilityHint("Finishes setup and opens search")
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .wbToast($viewModel.toast)
        .sensoryFeedback(Haptics.land(), trigger: viewModel.picked.count) { old, new in new > old }
        .task {
            viewModel.pendingStore = pendingStore
            if viewModel.phase == .loading { await viewModel.load() }
        }
    }

    // MARK: Tower

    private var tower: some View {
        ZStack {
            if viewModel.picked.isEmpty {
                EmptyTower().transition(.opacity)
            } else {
                WristbandTower(
                    bands: viewModel.picked.map { .init(id: $0.id, style: BandStyle(eventID: $0.id)) },
                    label: "\(viewModel.picked.count) in your stack"
                )
                .transition(.opacity)
            }
        }
        // Room for a full pile, so the list doesn't jump on every tap.
        .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : 170)
        .wbAnimation(Motion.standard, value: viewModel.picked.isEmpty)
    }

    // MARK: List

    @ViewBuilder
    private var list: some View {
        switch viewModel.phase {
        case .loading:
            VStack(spacing: Spacing.xs) {
                ForEach(0..<ReadyModel.rowCount, id: \.self) { _ in
                    Capsule().fill(Color.wbFill).frame(height: 64)
                }
            }
            .wbSkeleton("Loading shows")
        case .loaded(let events):
            VStack(spacing: Spacing.xs) {
                ForEach(events) { event in
                    let isPicked = viewModel.isPicked(event)
                    Button { viewModel.toggle(event) } label: {
                        WristbandView(
                            wristband: Wristband(eventName: event.name, venueName: event.venueName, date: event.startsAt,
                                                 score: nil, serial: nil, eventID: event.id),
                            size: .row, variant: isPicked ? .yours : .notLogged
                        )
                        .wbAnimation(Motion.standard, value: isPicked)
                    }
                    .buttonStyle(.wbPress)
                    .accessibilityLabel("\(event.name), \(event.venueName), \(event.startsAt.formatted(date: .long, time: .omitted))")
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                    .accessibilityHint(isPicked ? "Takes it off your stack" : "Adds it to your stack")
                }
            }
        }
    }

    private var bottomBar: some View {
        Button {
            Task {
                guard let count = await viewModel.collect() else { return }
                if onSearch != nil { viewModel.startChecklist() }
                onDone(count)
            }
        } label: {
            Text(viewModel.isCollecting ? "Collecting\u{2026}" : isEmpty ? "Explore first" : ReadyModel.ctaTitle(picked: viewModel.picked.count))
                .contentTransition(.numericText())
        }
        .buttonStyle(.wbOrange)
        .disabled(viewModel.isCollecting)
        .wbAnimation(Motion.standard, value: viewModel.picked.count)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Self.contentBottomPadding)
        .background(Color.wbPaper)
    }
}

// MARK: - Previews

#if DEBUG
private func previewEvents() -> [Event] {
    let now = Date.now
    return [
        ("Night Fever", "Rogers Place", -1), ("Bon Iver", "Commonwealth Stadium", -9),
        ("A Very Long Tour Name That Keeps Going", "Winspear Centre", -40),
    ].map { name, venue, days in
        Event(id: UUID(), name: name, venueName: venue, venueCity: "Edmonton",
              startsAt: now.addingTimeInterval(Double(days) * 86_400), year: 2026, source: "seed", sourceId: name)
    }
}

#Preview("ReadyStepView") {
    ReadyStepView(viewModel: ReadyStepViewModel(reader: PreviewReadyEventsReader(events: previewEvents())))
}
#Preview("ReadyStepView, from Stack") {
    ReadyStepView(events: previewEvents(), onClose: {}, onDone: { _ in })
}
#Preview("ReadyStepView, empty") {
    ReadyStepView(viewModel: ReadyStepViewModel(reader: PreviewReadyEventsReader(fails: true)))
}
#Preview("ReadyStepView, loading") {
    ReadyStepView(viewModel: ReadyStepViewModel(reader: PreviewReadyEventsReader(isLoading: true)))
}
#Preview("ReadyStepView, AX5") {
    ReadyStepView(viewModel: ReadyStepViewModel(reader: PreviewReadyEventsReader(events: previewEvents())))
        .environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("ReadyStepView, Reduce Motion") {
    ReadyStepView(viewModel: ReadyStepViewModel(reader: PreviewReadyEventsReader(events: previewEvents())))
        .environment(\.wbReduceMotion, true)
}
#endif
