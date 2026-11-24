//
//  ReadyStepView.swift
//  wristband
//
//  A15 You're in (F9-07), the last step, no progress bar.
//  Design reference: design/v4/screens/V4Ready.dc.html. Off-grid values are HTML values.
//
//  "I was there" runs the same Log sheet and Reveal as EventDetailView (F4-03), minus its
//  Profile hand-off: here Reveal's Done finishes onboarding and lands on Discover.
//

import SwiftUI

struct ReadyStepView: View {

    private static let overlineTopPadding: CGFloat = 20   // V4Ready overline top
    private static let titleTopGap: CGFloat = 8           // V4Ready title margin
    private static let subtitleTopGap: CGFloat = 10       // V4Ready subtitle margin
    private static let listTopGap: CGFloat = 16           // V4Ready list margin
    private static let searchTopGap: CGFloat = 8          // V4Ready search link margin
    private static let searchMinHeight: CGFloat = 44
    private static let importHeight: CGFloat = 54         // V4Ready import button height
    private static let exploreHeight: CGFloat = 48        // V4Ready "Explore first" height
    private static let contentBottomPadding: CGFloat = 34

    private static let emptySubtitle = "Search for the last show you went to and log it."

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @State private var viewModel: ReadyStepViewModel
    @State private var logViewModel: EventDetailViewModel?
    @State private var logEvent: Event?
    // Log flow choreography, copied from EventDetailView (F4-03).
    @State private var showLogSheet = false
    @State private var showReveal = false
    /// Set by Done; onboarding finishes after the cover is gone.
    @State private var revealDone = false
    @State private var logSheetOnScreen = false
    /// True while a row loads its prefill, so a second tap can't start another flow.
    @State private var isOpening = false
    private let onDone: () -> Void
    private let onSearch: () -> Void

    init(onDone: @escaping () -> Void, onSearch: @escaping () -> Void) {
        _viewModel = State(initialValue: ReadyStepViewModel(reader: SupabaseReadyEventsReader.live))
        self.onDone = onDone
        self.onSearch = onSearch
    }

#if DEBUG
    init(viewModel: ReadyStepViewModel, onDone: @escaping () -> Void = {}, onSearch: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onDone = onDone
        self.onSearch = onSearch
    }
#endif

    private var events: [Event] {
        if case .loaded(let events) = viewModel.phase { return events }
        return []
    }

    private var isEmpty: Bool {
        if case .loaded(let events) = viewModel.phase { return events.isEmpty }
        return false
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                headerBlock
                list.padding(.top, Self.listTopGap)
                searchLink.padding(.top, Self.searchTopGap)
                // At accessibility sizes a pinned bar would swallow the screen, so it scrolls with the content.
                if dynamicTypeSize.isAccessibilitySize { bottomBar.padding(.horizontal, -Spacing.lg) }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Self.overlineTopPadding)
            .padding(.bottom, Spacing.md)
        }
        .scrollIndicators(.hidden)
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize { bottomBar }
        }
        .task {
            await viewModel.load()
            if isEmpty { AccessibilityNotification.Announcement(Self.emptySubtitle).post() }
        }
        .wbToast(toastBinding)
        .sheet(isPresented: $showLogSheet, onDismiss: {
            logSheetOnScreen = false
            if logViewModel?.lastOutcome != nil { showReveal = true }
        }) {
            if let logViewModel, let logEvent {
                LogSheetView(event: logEvent, prefill: logViewModel.prefill, onCollect: { draft, photos in
                    logViewModel.collect(draft, photos: photos)
                })
                .onAppear { logSheetOnScreen = true }
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationBackground(Color.wbPaper)
            }
        }
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showLogSheet) { _, new in new }
        .onChange(of: logViewModel?.lastOutcome) { _, newOutcome in
            if newOutcome != nil, !logSheetOnScreen { showReveal = true }
        }
        .fullScreenCover(isPresented: $showReveal, onDismiss: {
            logViewModel?.clearRevealState()
            // Finish after the cover is gone so the route never changes under a presented cover.
            if revealDone {
                revealDone = false
                onDone()
            }
        }) {
            if let wristband = logViewModel?.collectedWristband, let outcome = logViewModel?.lastOutcome {
                RevealView(wristband: wristband, outcome: outcome, photoNotice: logViewModel?.photoNotice) {
                    revealDone = true
                    showReveal = false
                }
            }
        }
    }

    private var toastBinding: Binding<WBToastContent?> {
        Binding(get: { logViewModel?.collectToast }, set: { logViewModel?.collectToast = $0 })
    }

    // MARK: - Pieces

    private var headerBlock: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        let name = viewModel.greetingName
        let lead = name.map { "You're in, \($0)." } ?? "You're in."
        let title = "\(lead)\(isAccessibility ? " " : "\n")Get your first wristband."
        return VStack(alignment: .leading, spacing: 0) {
            Text("Account ready")
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)

            Text(title)
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Self.titleTopGap)
                .accessibilityAddTraits(.isHeader)

            Text(isEmpty ? Self.emptySubtitle : "Were you at any of these? Logging one takes about ten seconds.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Self.subtitleTopGap)
        }
    }

    @ViewBuilder
    private var list: some View {
        switch viewModel.phase {
        case .loading:
            VStack(spacing: 0) {
                ForEach(0..<ReadyModel.rowCount, id: \.self) { index in
                    ReadyEventRow(event: Self.placeholderEvent, now: .now, isDisabled: true, onLog: {})
                    if index < ReadyModel.rowCount - 1 { Color.wbHairline.frame(height: 1) }
                }
            }
            .redacted(reason: .placeholder)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading shows")
        case .loaded(let events):
            VStack(spacing: 0) {
                ForEach(events) { event in
                    ReadyEventRow(event: event, now: .now, isDisabled: isOpening) { open(event) }
                    if event.id != events.last?.id { Color.wbHairline.frame(height: 1) }
                }
            }
        }
    }

    private var searchLink: some View {
        Button(action: onSearch) {
            Label("Search for a different show", systemImage: "magnifyingglass")
                .wbType(.wideButtonLabel)
                .foregroundStyle(Color.wbOrangeText)
                .frame(minHeight: Self.searchMinHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Finishes setup and opens search")
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            ticketmasterCapsule
            Button(action: onDone) {
                Text("Explore first")
                    .wbType(.linkRow)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, minHeight: Self.exploreHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Finishes setup and opens Discover")
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Self.contentBottomPadding)
        .frame(maxWidth: .infinity)
        .background(Color.wbPaper)
    }

    /// Static, not a button: there is no import yet (TicketmasterImportRow precedent).
    private var ticketmasterCapsule: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            Image(systemName: "ticket")
            Text("Import from Ticketmaster")
            Text("Soon").foregroundStyle(Color.wbSecondary)
        }
        .wbType(.buttonLabel)
        .foregroundStyle(Color.wbInk)
        .multilineTextAlignment(.center)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Self.importHeight)
        .background(RoundedRectangle(cornerRadius: Self.importHeight / 2, style: .continuous).fill(Color.wbFill))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Import from Ticketmaster. Not available yet.")
    }

    // MARK: - Log flow

    private func open(_ event: Event) {
        guard !isOpening, logViewModel?.collectInFlight != true else { return }
        isOpening = true
        let model = EventDetailViewModel(event: event)
        model.pendingWritesStore = pendingStore
        logViewModel = model
        logEvent = event
        Task {
            await model.load()
            if model.shouldAutoOpenLog() { showLogSheet = true }
            isOpening = false
        }
    }

    private static let placeholderEvent = Event(
        id: UUID(), name: "Placeholder show name", venueName: "Venue", venueCity: nil,
        startsAt: .now, year: 2026, source: "seed", sourceId: "placeholder"
    )
}

// MARK: - Row

private struct ReadyEventRow: View {

    private static let verticalPadding: CGFloat = 10   // V4Ready row padding

    let event: Event
    let now: Date
    let isDisabled: Bool
    let onLog: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        let layout = isAccessibility
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        let when = ReadyModel.whenLabel(for: event.startsAt, now: now)
        layout {
            DateTile(month: WristbandView.stubMonth(from: event.startsAt),
                     day: WristbandView.stubDay(from: event.startsAt), filled: false)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.name)
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(isAccessibility ? nil : 1)
                    .truncationMode(.tail)
                Text("\(event.venueName) · \(when)")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("I was there", action: onLog)
                .buttonStyle(WBPillButtonStyle(.fill))
                .fixedSize()
                .disabled(isDisabled)
                .accessibilityHint("Opens the show logging flow.")
        }
        .padding(.vertical, Self.verticalPadding)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.name). \(event.venueName). \(ReadyModel.spokenWhen(for: event.startsAt, now: now)).")
        .accessibilityAction(named: "I was there", onLog)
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
#Preview("ReadyStepView, no name") {
    ReadyStepView(viewModel: ReadyStepViewModel(reader: PreviewReadyEventsReader(
        profile: ReadyProfile(), events: previewEvents())))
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
