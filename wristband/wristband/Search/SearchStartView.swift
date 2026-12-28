//
//  SearchStartView.swift
//  wristband
//
//  The sheet behind the + button (design/v8/Search.dc.html): title and close, the search field, then
//  "Were you there?" and recent searches until you type, results after.
//

import SwiftUI

// MARK: - SearchStartView

/// Root view for the search sheet.
///
/// Owns both view-models for the duration of the sheet presentation.
/// `resultsVM` owns the single `RecentSearchesStore` instance for the whole sheet
/// so B02 Recent and B03 recents-add share the same list.
struct SearchStartView: View {

    @Environment(\.dismiss) private var dismiss

    @State private var vm = SearchStartViewModel()
    @State private var resultsVM = SearchResultsViewModel()

    var body: some View {
        SearchStartContent(vm: vm, resultsVM: resultsVM, onCancel: { dismiss() })
            .task { await vm.load() }
    }
}

// MARK: - SearchStartContent

/// Layout and presentation for the search sheet.
/// Accepts injected vm and resultsVM so previews can pass in stub-backed instances.
struct SearchStartContent: View {

    let vm: SearchStartViewModel
    @Bindable var resultsVM: SearchResultsViewModel
    let onCancel: () -> Void

    @Namespace private var heroNamespace
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride
    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.md) {
                HStack(alignment: .top) {
                    Text("What did you see?")
                        .wbType(.profileName)
                        .foregroundStyle(Color.wbInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    WBCircleButton("Close", systemImage: "xmark", action: onCancel)
                }
                .padding(.horizontal, Spacing.lg)

                WBSearchField(text: $resultsVM.query, prompt: "Shows, artists, venues, people", label: "Search")
                    .onSubmit { Task { await resultsVM.onSubmit() } }
                    .padding(.horizontal, Spacing.lg)

                if resultsVM.hasQuery {
                    SearchTabBar(selectedTab: $resultsVM.selectedTab)
                        .transition(.opacity)
                }

                ScrollView {
                    if resultsVM.hasQuery {
                        SearchResultsContent(vm: resultsVM, heroNamespace: heroNamespace)
                            .transition(.opacity)
                    } else {
                        VStack(alignment: .leading, spacing: Spacing.xl) {
                            wereYouThereSection
                            recentSection
                            SearchRequestCard(vm: resultsVM)
                        }
                        .padding(.horizontal, Spacing.lg)
                        .padding(.top, Spacing.xs)
                        .padding(.bottom, Spacing.xxl)
                        .transition(.opacity)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .padding(.top, Spacing.lg)
            .wbAnimation(Motion.standard, value: resultsVM.hasQuery)
            .background(Color.wbPaper)
            .toolbar(.hidden, for: .navigationBar)
            // F3-01b: zoom transition from the tapped row (B02 and B03).
            // Falls back to the standard push when Reduce Motion is on.
            .navigationDestination(item: $resultsVM.pushedEvent) { event in
                if reduceMotion {
                    EventDetailView(event: event, openLogOnLoad: resultsVM.logOnOpen)
                } else {
                    EventDetailView(event: event, openLogOnLoad: resultsVM.logOnOpen)
                        .navigationTransition(.zoom(sourceID: event.id, in: heroNamespace))
                }
            }
            .navigationDestination(item: $resultsVM.pushedFriend) { friend in
                FriendProfileView(friend: friend)
            }
        }
        // F2-04: toast overlays the full NavigationStack (B02 and B03 share one resultsVM).
        .wbToast($resultsVM.toast)
        .onChange(of: resultsVM.pushedEvent == nil) { _, isBack in
            guard isBack else { return }
            Task {
                await vm.load()
                await resultsVM.refreshLogged()
            }
        }
        .onChange(of: resultsVM.query) { _, newValue in
            Task { await resultsVM.onQueryChange(newValue) }
        }
    }

    // MARK: - Were you there? section

    @ViewBuilder
    private var wereYouThereSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Were you there?")
                .wbType(.title)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)

            Text("Shows from the last few days")
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
                .padding(.top, Spacing.xxs)

            wereYouThereContent
                .padding(.top, Spacing.xs)
        }
    }

    @ViewBuilder
    private var wereYouThereContent: some View {
        if vm.isLoading {
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in
                    SearchShowRow(event: .placeholder(), detail: "Last night · Venue name", isLogged: false, score: nil)
                }
            }
            .redacted(reason: .placeholder)
            .wbSkeleton("Loading shows")
        } else if let error = vm.lastError {
            Text(error)
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
        } else if vm.events.isEmpty {
            Text("No shows near you this week.")
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
        } else {
            VStack(spacing: 0) {
                ForEach(vm.events) { event in
                    SearchShowRow(
                        event: event,
                        detail: "\(vm.relativeDay(for: event.startsAt)) · \(event.venueName)",
                        isLogged: vm.isLogged(event),
                        score: vm.score(for: event),
                        onOpen: { resultsVM.openEvent(event) },
                        onLog: { resultsVM.openEvent(event, log: true) }
                    )
                    .matchedTransitionSource(id: event.id, in: heroNamespace)
                }
            }
        }
    }

    // MARK: - Recent section

    @ViewBuilder
    private var recentSection: some View {
        let recents = resultsVM.recentSearches
        if !recents.recent.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Recent")
                    .wbType(.title)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 0) {
                    ForEach(recents.recent.prefix(5), id: \.self) { term in
                        RecentSearchRow(term: term) {
                            Task { await resultsVM.selectRecent(term) }
                        }
                    }
                }
                .padding(.top, Spacing.xxs)
            }
        }
    }
}

// MARK: - RecentSearchRow

private struct RecentSearchRow: View {

    let term: String
    let onSelect: () -> Void

    var body: some View {
        Button {
            onSelect()
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "clock")
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)

                Text(term)
                    .wbType(.body)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.wbSecondary.opacity(0.6))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Recent search: \(term)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - SearchRequestCard

private struct SearchRequestCard: View {

    let vm: SearchResultsViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text("Can't find your show?").wbType(.headline).foregroundStyle(Color.wbInk)
                Text("Tell us and we'll add it.").wbType(.meta).foregroundStyle(Color.wbInkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Request") { Task { await vm.requestShow(query: nil) } }
                .buttonStyle(WBPillButtonStyle(.paper))
                .fixedSize()
                .disabled(vm.isRequestingShow)
                .accessibilityLabel("Request a show")
                .accessibilityHint("Sends a request to our team.")
                .accessibilityValue(vm.isRequestingShow ? "Sending" : "")
        }
        .padding(Spacing.lg)
        .background(Color.wbFill, in: .rect(cornerRadius: Radius.sheet, style: .continuous))
    }
}

// MARK: - Preview readers (file-private)

private struct PreviewEventsReader: EventsReader {
    let events: [Event]
    func search(query: String, limit: Int) async throws -> [Event] { events }
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] { events }
}

private struct PreviewHangingEventsReader: EventsReader {
    func search(query: String, limit: Int) async throws -> [Event] {
        try await Task.sleep(for: .seconds(60)); return []
    }
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] {
        try await Task.sleep(for: .seconds(60)); return []
    }
}

private struct PreviewErrorEventsReader: EventsReader {
    struct PreviewError: Error {}
    func search(query: String, limit: Int) async throws -> [Event] { throw PreviewError() }
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] { throw PreviewError() }
}

private struct PreviewWristbandsReader: WristbandsReader {
    let loggedIDs: Set<UUID>
    func loggedScores(in eventIDs: [UUID]) async throws -> [UUID: Int?] {
        Dictionary(uniqueKeysWithValues: loggedIDs.map { ($0, 9) })
    }
}

// MARK: - Preview sample data

private let previewNow = Date()

private let previewEvent1 = Event(
    id: UUID(), name: "Night Fever", venueName: "Rogers Place", venueCity: "Edmonton",
    startsAt: previewNow, year: 2026, source: "test", sourceId: "1"
)
private let previewEvent2 = Event(
    id: UUID(), name: "Sundial Club", venueName: "Midway", venueCity: "Edmonton",
    startsAt: previewNow.addingTimeInterval(-86400), year: 2026, source: "test", sourceId: "2"
)
private let previewEvent3 = Event(
    id: UUID(), name: "The Velvet Hours", venueName: "Union Hall", venueCity: "Edmonton",
    startsAt: previewNow.addingTimeInterval(-86400 * 2), year: 2026, source: "test", sourceId: "3"
)

private func makePreviewDefaults(suite: String) -> UserDefaults {
    let d = UserDefaults(suiteName: suite)!
    d.removeObject(forKey: "wb.recentSearches.v1")
    return d
}

private func makePreviewDefaultsWithTerms(suite: String) -> UserDefaults {
    let d = UserDefaults(suiteName: suite)!
    d.set(["Night Fever", "Folk Fest 2026", "The Starlite Room"], forKey: "wb.recentSearches.v1")
    return d
}

// MARK: - Preview stub writers (file-private)

private struct PreviewSuccessEventRequestWriter: EventRequestWriter {
    func create(query: String?) async throws { }
}

private struct PreviewErrorEventRequestWriter: EventRequestWriter {
    struct E: Error {}
    func create(query: String?) async throws { throw E() }
}

private func makePreviewContent(
    eventsReader: any EventsReader,
    loggedIDs: Set<UUID> = [],
    defaults: UserDefaults,
    eventRequestWriter: (any EventRequestWriter)? = nil
) -> some View {
    let startVM = SearchStartViewModel(
        eventsReader: eventsReader,
        wristbandsReader: PreviewWristbandsReader(loggedIDs: loggedIDs),
        now: { previewNow }
    )
    let recents = RecentSearchesStore(defaults: defaults)
    let resultsVM = SearchResultsViewModel(
        eventsStore: EventsStore(reader: eventsReader, debounceDuration: .zero),
        recentSearches: recents,
        wristbandsReader: PreviewWristbandsReader(loggedIDs: loggedIDs),
        eventRequestWriter: eventRequestWriter ?? PreviewSuccessEventRequestWriter()
    )
    // SearchStartView owns `.task { load() }` at runtime; previews render SearchStartContent directly.
    return SearchStartContent(vm: startVM, resultsVM: resultsVM, onCancel: {})
        .task { await startVM.load() }
}

// MARK: - Previews

#Preview("SearchStartView · default") {
    makePreviewContent(
        eventsReader: PreviewEventsReader(events: [previewEvent1, previewEvent2, previewEvent3]),
        loggedIDs: [previewEvent1.id],
        defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.default")
    )
}

#Preview("SearchStartView · loading") {
    makePreviewContent(
        eventsReader: PreviewHangingEventsReader(),
        defaults: makePreviewDefaults(suite: "preview.b02.loading")
    )
}

#Preview("SearchStartView · error") {
    makePreviewContent(
        eventsReader: PreviewErrorEventsReader(),
        defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.error")
    )
}

#Preview("SearchStartView · empty events, no recents") {
    makePreviewContent(
        eventsReader: PreviewEventsReader(events: []),
        defaults: makePreviewDefaults(suite: "preview.b02.empty")
    )
}

#Preview("SearchStartView · AX5") {
    makePreviewContent(
        eventsReader: PreviewEventsReader(events: [
            previewEvent1,
            Event(id: UUID(), name: "Night Fever at Rogers Place with a Very Long Name",
                  venueName: "Rogers Place — Edmonton, AB", venueCity: "Edmonton",
                  startsAt: previewNow.addingTimeInterval(-86400), year: 2026, source: "test", sourceId: "ax1")
        ]),
        loggedIDs: [previewEvent1.id],
        defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.ax5")
    )
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("SearchStartView · Reduce Motion") {
    makePreviewContent(
        eventsReader: PreviewEventsReader(events: [previewEvent1]),
        defaults: makePreviewDefaults(suite: "preview.b02.rm")
    )
    .environment(\.wbReduceMotion, true)
}

#Preview("SearchStartView · B02 toast visible (success)") {
    makePreviewContent(
        eventsReader: PreviewEventsReader(events: [previewEvent1, previewEvent2, previewEvent3]),
        loggedIDs: [previewEvent1.id],
        defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.toast.success"),
        eventRequestWriter: PreviewSuccessEventRequestWriter()
    )
    .wbToast(.constant(WBToastContent(
        message: "Thanks. We'll look into it.",
        variant: .success
    )))
}

#Preview("SearchStartView · B02 toast visible (error)") {
    makePreviewContent(
        eventsReader: PreviewEventsReader(events: [previewEvent1, previewEvent2, previewEvent3]),
        loggedIDs: [previewEvent1.id],
        defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.toast.error"),
        eventRequestWriter: PreviewErrorEventRequestWriter()
    )
    .wbToast(.constant(WBToastContent(
        message: "We couldn't send your request. Please try again.",
        variant: .error
    )))
}
