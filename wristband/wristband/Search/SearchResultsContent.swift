//
//  SearchResultsContent.swift
//  wristband
//
//  B03 search-results layout (F2-03).
//  Rendered inside SearchStartView's ScrollView when resultsVM.hasQuery == true.
//
//  Sections (driven by selectedTab):
//    Shows  — EventsStore / events.search
//    People — PeopleSearchStore
//

import SwiftUI

// MARK: - SearchResultsContent

/// Results sections for the B03 layout. Receives a fully-loaded `SearchResultsViewModel`.
///
/// The tab row (SearchTabBar) lives in the non-scrolling header above this view;
/// this view only renders the section bodies based on `vm.selectedTab`.
struct SearchResultsContent: View {

    let vm: SearchResultsViewModel
    /// Zoom-transition namespace from the enclosing `SearchStartContent`.
    /// Nil in previews, where the rows render without a zoom source.
    var heroNamespace: Namespace.ID? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            errorRow
            showsSection
            peopleSection
            emptyState
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.xxl + Spacing.xs)
    }

    // MARK: - Error

    @ViewBuilder
    private var errorRow: some View {
        if let error = vm.eventsStore.lastError {
            SearchErrorRow(message: error) { Task { await vm.retry() } }
                .padding(.top, Spacing.xl)
                .padding(.bottom, Spacing.xs)
        }
    }

    // MARK: - Shows section

    @ViewBuilder
    private var showsSection: some View {
        // V4Search shows a section only when it has content (HTML `showShows`).
        if (vm.selectedTab == .all || vm.selectedTab == .shows),
           vm.eventsStore.isLoading || !vm.eventsStore.results.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                sectionHeader("Shows")
                showsContent
            }
            .padding(.top, Spacing.xs)
        }
    }

    @ViewBuilder
    private var showsContent: some View {
        if vm.eventsStore.isLoading {
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in
                    SearchShowRow(event: .placeholder(), detail: "Apr 5, 2026 · Venue name", isLogged: false, score: nil)
                }
            }
            .redacted(reason: .placeholder)
            .wbSkeleton("Loading shows")
        } else {
            VStack(spacing: 0) {
                ForEach(vm.eventsStore.results) { event in
                    SearchShowRow(
                        event: event,
                        detail: "\(event.startsAt.formatted(.dateTime.month(.abbreviated).day().year())) · \(event.venueName)",
                        isLogged: vm.loggedScores.keys.contains(event.id),
                        score: vm.loggedScores[event.id] ?? nil,
                        onOpen: { vm.onResultOpened(event) },
                        onLog: { vm.onResultOpened(event, log: true) }
                    )
                    .matchedTransitionSource(id: event.id, in: heroNamespace)
                    .transition(.opacity)
                }
            }
            .wbAnimation(Motion.standard, value: vm.eventsStore.results.map(\.id))
        }
    }

    // MARK: - People section

    @ViewBuilder
    private var peopleSection: some View {
        if vm.selectedTab == .all || vm.selectedTab == .people {
            let persons = vm.people.results
            if !persons.isEmpty || vm.people.errorMessage != nil {
                VStack(alignment: .leading, spacing: 0) {
                    sectionHeader("People")
                    if let message = vm.people.errorMessage {
                        Text(message)
                            .wbType(.meta)
                            .foregroundStyle(Color.wbSecondary)
                            .padding(.top, Spacing.xxs)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                    VStack(spacing: 0) {
                        ForEach(persons) { person in
                            PersonRow(person: person) { vm.openPerson(person) }
                        }
                    }
                    .padding(.top, Spacing.xxs)
                }
                .padding(.top, Spacing.section)
            }
        }
    }

    // MARK: - Empty state

    @ViewBuilder
    private var emptyState: some View {
        if vm.filteredEmptyState(for: vm.selectedTab) {
            SearchEmptyState(query: vm.query, vm: vm)
        }
    }

    // MARK: - Section header helper

    private func sectionHeader(_ label: String) -> some View {
        Text(label)
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, Spacing.xxs)
    }
}

// MARK: - SearchErrorRow

/// A failed load in the search sheet, with a way out that isn't retyping or reopening the sheet.
struct SearchErrorRow: View {

    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(message)
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
            Button("Retry", action: onRetry)
                .buttonStyle(.wbPill)
        }
    }
}

// MARK: - SearchTabBar

struct SearchTabBar: View {

    @Binding var selectedTab: SearchResultTab

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                ForEach(SearchResultTab.allCases) { tab in
                    WBChip(title: tab.displayName, isOn: selectedTab == tab) { selectedTab = tab }
                }
            }
        }
        .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
        .sensoryFeedback(Haptics.selection(), trigger: selectedTab)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Result type")
    }
}

// MARK: - SearchEmptyState

private struct SearchEmptyState: View {

    let query: String
    let vm: SearchResultsViewModel

    var body: some View {
        VStack(spacing: Spacing.lg) {
            VStack(spacing: Spacing.xs) {
                Text("Nothing for \u{201C}\(query)\u{201D}")
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                Text("Check the spelling, or tell us and we'll add it.")
                    .wbType(.body)
                    .foregroundStyle(Color.wbInkMuted)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)

            Button("Request this show") { Task { await vm.requestShow(query: query) } }
                .buttonStyle(.wbInk)
                .fixedSize(horizontal: true, vertical: false)
                .disabled(vm.isRequestingShow)
                .accessibilityHint("Sends the show name to our team.")
                .accessibilityValue(vm.isRequestingShow ? "Sending" : "")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl + Spacing.xxl)
        .padding(.horizontal, Spacing.lg)
    }
}

// MARK: - Optional matchedTransitionSource helper

private extension View {
    /// Applies `matchedTransitionSource(id:in:)` when `namespace` is non-nil.
    /// A nil namespace is the no-op path: previews and Reduce Motion fallback.
    @ViewBuilder
    func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

#if DEBUG
// MARK: - Preview helpers (file-private)

private struct PreviewSuccessEventRequestWriter: EventRequestWriter {
    func create(query: String?) async throws { }
}

private struct PreviewErrorEventRequestWriter: EventRequestWriter {
    struct E: Error {}
    func create(query: String?) async throws { throw E() }
}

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
    struct E: Error {}
    func search(query: String, limit: Int) async throws -> [Event] { throw E() }
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] { throw E() }
}

private struct PreviewWristbandsReader: WristbandsReader {
    let loggedIDs: Set<UUID>
    func loggedScores(in eventIDs: [UUID]) async throws -> [UUID: Int?] {
        Dictionary(uniqueKeysWithValues: loggedIDs.map { ($0, 9) })
    }
}

private let previewNow = Date()

private let previewNightEvents: [Event] = [
    Event(id: UUID(), name: "Night Fever", venueName: "Rogers Place", venueCity: "Edmonton",
          startsAt: previewNow, year: 2026, source: "test", sourceId: "1"),
    Event(id: UUID(), name: "Night Owl Sessions", venueName: "Union Hall", venueCity: "Edmonton",
          startsAt: previewNow.addingTimeInterval(-86400), year: 2026, source: "test", sourceId: "2"),
    Event(id: UUID(), name: "Night Terror", venueName: "Midway", venueCity: "Edmonton",
          startsAt: previewNow.addingTimeInterval(-86400 * 2), year: 2026, source: "test", sourceId: "3"),
]

private func makeResultsVM(
    events: [Event],
    loggedIDs: Set<UUID> = [],
    query: String,
    debounceDuration: Duration = .zero,
    errorReader: Bool = false,
    writer: (any EventRequestWriter)? = nil
) -> SearchResultsViewModel {
    let reader: any EventsReader = errorReader
        ? PreviewErrorEventsReader()
        : PreviewEventsReader(events: events)
    let store = EventsStore(reader: reader, debounceDuration: debounceDuration)
    let wbReader = PreviewWristbandsReader(loggedIDs: loggedIDs)
    let vm = SearchResultsViewModel(
        eventsStore: store,
        wristbandsReader: wbReader,
        people: PeopleSearchStore(searcher: PreviewPeopleSearch(mode: .empty), currentUserID: { PreviewFollowsClient.me }),
        eventRequestWriter: writer
    )
    vm.query = query
    return vm
}

// MARK: - Previews

#Preview("SearchResultsContent · default (query: night)") {
    let vm = makeResultsVM(events: previewNightEvents, query: "night")
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .task {
        await vm.eventsStore.search(query: "night")
        await vm.eventsStore.awaitSearch()
    }
}

#Preview("SearchResultsContent · loading") {
    let vm = makeResultsVM(events: [], query: "night", debounceDuration: .seconds(60))
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .task { await vm.eventsStore.search(query: "night") }
}

#Preview("SearchResultsContent · empty (query: velvet hors)") {
    let vm = makeResultsVM(events: [], query: "velvet hors")
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .task {
        await vm.eventsStore.search(query: "velvet hors")
        await vm.eventsStore.awaitSearch()
    }
}

#Preview("SearchResultsContent · error") {
    let vm = makeResultsVM(events: [], query: "night", errorReader: true)
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .task {
        await vm.eventsStore.search(query: "night")
        await vm.eventsStore.awaitSearch()
    }
}

#Preview("SearchResultsContent · AX5") {
    let vm = makeResultsVM(events: previewNightEvents, query: "night")
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
    .task {
        await vm.eventsStore.search(query: "night")
        await vm.eventsStore.awaitSearch()
    }
}

#Preview("SearchResultsContent · empty with toast (success)") {
    let vm = makeResultsVM(
        events: [],
        query: "velvet hors",
        writer: PreviewSuccessEventRequestWriter()
    )
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .wbToast(.constant(WBToastContent(
        message: "Thanks. We'll look into it.",
        variant: .success
    )))
    .task {
        await vm.eventsStore.search(query: "velvet hors")
        await vm.eventsStore.awaitSearch()
    }
}

#Preview("SearchResultsContent · empty with toast (error)") {
    let vm = makeResultsVM(
        events: [],
        query: "velvet hors",
        writer: PreviewErrorEventRequestWriter()
    )
    ScrollView {
        SearchResultsContent(vm: vm)
    }
    .background(Color.wbPaper)
    .wbToast(.constant(WBToastContent(
        message: "We couldn't send your request. Please try again.",
        variant: .error
    )))
    .task {
        await vm.eventsStore.search(query: "velvet hors")
        await vm.eventsStore.awaitSearch()
    }
}
#endif
