//
//  SearchResultsContent.swift
//  wristband
//
//  B03 search-results layout (F2-03).
//  Rendered inside SearchStartView's ScrollView when resultsVM.hasQuery == true.
//
//  Sections (driven by selectedTab):
//    Shows    — real data via EventsStore / events.search tsvector (F2-01)
//    Tours    — empty-state stub ("No tours yet. Coming in F11.") // F11:
//    Festivals — empty-state stub ("No festivals yet. Coming in F11.") // F11:
//    People   — one placeholder row (Nina Kaur) filtered by query match
//
//  Row taps to event detail are inert; F3-01 owns the drill-in.
//  Log pill is inert; F4 owns that flow.
//  Follow pill is inert; F7 owns that flow.
//  Request pill is inert; F2-04 owns the insert.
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
            toursSection
            festivalsSection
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
            Text(error)
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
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
                sectionHeader("SHOWS")
                showsContent
            }
            .padding(.top, Spacing.xs)
        }
    }

    @ViewBuilder
    private var showsContent: some View {
        if vm.eventsStore.isLoading {
            // Loading skeleton: three redacted rows, same approach as WereYouThereRow.
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { index in
                    SearchShowsRow(
                        event: .placeholder,
                        isLogged: false,
                        onLog: {},
                        onOpen: {}
                    )
                    .redacted(reason: .placeholder)

                    if index < 2 {
                        Color.wbHairline.frame(height: 1)
                    }
                }
            }
            .padding(.top, Spacing.xxs)
        } else {
            let events = vm.eventsStore.results
            if !events.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                        SearchShowsRow(
                            event: event,
                            isLogged: vm.loggedEventIDs.contains(event.id),
                            onLog: { /* F4: wire log / collect flow */ },
                            onOpen: { vm.onResultOpened(event) /* F3-01: push detail */ }
                        )
                        // F3-01b: mark row as the zoom transition source.
                        .matchedTransitionSource(id: event.id, in: heroNamespace)

                        if index < events.count - 1 {
                            Color.wbHairline.frame(height: 1)
                        }
                    }
                }
                .padding(.top, Spacing.xxs)
            }
        }
    }

    // MARK: - Tours section

    @ViewBuilder
    private var toursSection: some View {
        // Stub only on its own tab: V4Search hides empty sections on All.
        if vm.selectedTab == .tours {
            VStack(alignment: .leading, spacing: 0) {
                sectionHeader("TOURS")
                // F11: replace with real tours when tour model ships.
                Text("No tours yet. Coming in F11.")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .padding(.top, Spacing.xxs)
                    .accessibilityLabel("No tours yet. Coming in a future update.")
            }
            .padding(.top, Spacing.section)
        }
    }

    // MARK: - Festivals section

    @ViewBuilder
    private var festivalsSection: some View {
        // Stub only on its own tab: V4Search hides empty sections on All.
        if vm.selectedTab == .festivals {
            VStack(alignment: .leading, spacing: 0) {
                sectionHeader("FESTIVALS")
                // F11: replace with real festivals when festival model ships.
                Text("No festivals yet. Coming in F11.")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .padding(.top, Spacing.xxs)
                    .accessibilityLabel("No festivals yet. Coming in a future update.")
            }
            .padding(.top, Spacing.section)
        }
    }

    // MARK: - People section

    @ViewBuilder
    private var peopleSection: some View {
        if vm.selectedTab == .all || vm.selectedTab == .people {
            let persons = vm.people(for: vm.query)
            if !persons.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    sectionHeader("PEOPLE")
                    VStack(spacing: 0) {
                        ForEach(Array(persons.enumerated()), id: \.element.id) { index, person in
                            SearchPeopleRow(person: person)

                            if index < persons.count - 1 {
                                Color.wbHairline.frame(height: 1)
                            }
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
            .wbType(.overline)
            .textCase(.uppercase)
            .foregroundStyle(Color.wbSecondary)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, Spacing.xxs)
    }
}

// MARK: - SearchTabBar

/// Horizontally-scrollable segmented tab row. Lives in the non-scrolling header above the
/// scroll view, shown only when `hasQuery == true`.
///
/// V4Search lines 28–29: 34pt visual height, Capsule shape, 6pt gap.
struct SearchTabBar: View {

    @Binding var selectedTab: SearchResultTab

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) { // V4Search line 28: gap: 6px; off-grid, inline per spec
                ForEach(SearchResultTab.allCases) { tab in
                    tabButton(tab)
                }
            }
            .padding(.vertical, Spacing.xxs)
        }
        .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Result type")
    }

    private func tabButton(_ tab: SearchResultTab) -> some View {
        Button {
            selectedTab = tab
        } label: {
            Text(tab.displayName)
                .wbType(.pillLabel)
                .foregroundStyle(selectedTab == tab ? Color.wbPaper : Color.wbInk)
                .padding(.horizontal, Spacing.sm)
                .frame(minHeight: 34)
                .background(Capsule().fill(selectedTab == tab ? Color.wbInk : Color.wbFill))
                // Pad to 44pt hit area (HIG minimum; visual remains 34pt)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tab.displayName) results")
        .accessibilityAddTraits(selectedTab == tab ? [.isSelected] : [])
        .wbAnimation(Motion.standard, value: selectedTab)
    }
}

// MARK: - SearchShowsRow

private struct SearchShowsRow: View {

    let event: Event
    let isLogged: Bool
    let onLog: () -> Void
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        Button {
            onOpen()  // F3-01: push event detail view.
        } label: {
            layout {
                DateTile(
                    month: WristbandView.stubMonth(from: event.startsAt),
                    day: WristbandView.stubDay(from: event.startsAt),
                    filled: isLogged
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name)
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .truncationMode(.tail)

                    Text("\(event.venueName) · \(String(event.year))")  // String(): avoid "2,026" grouping
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                if !isLogged {
                    Button {
                        onLog()  // F4: wire log / collect flow.
                    } label: {
                        Text("Log")
                    }
                    .buttonStyle(WBPillButtonStyle(.orange))
                    .fixedSize()
                }
                // F4: when F4 lands, show "You + score" badge from user's own wristband score.
            }
            .padding(.vertical, Spacing.xs)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(event.name). \(event.venueName). \(event.year). " +
            (isLogged ? "Already logged." : "Not logged.")
        )
        .accessibilityHint("Double tap to open show details.")
        .accessibilityAction(named: "Log") {
            onLog()  // F4: wire log / collect flow.
        }
    }
}

// MARK: - SearchPeopleRow

private struct SearchPeopleRow: View {

    let person: SearchPersonStub

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        layout {
            // Avatar: wbFill placeholder circle. F7 adds real avatar images and pastel tokens.
            // Later F7: use a design token for the avatar background colour.
            Circle()
                .fill(Color.wbFill)
                .frame(width: 44, height: 44)
                .overlay(
                    Text(initials)
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                Text("@\(person.handle) · \(person.wristbandCount) wristbands · \(person.mutualCount) mutual")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Button {
                // F7: push profile / follow flow.
            } label: {
                Text("Follow")
            }
            .buttonStyle(WBPillButtonStyle(.ink))
            .fixedSize()
        }
        .padding(.vertical, Spacing.xs)
        // Row is inert in F2-03; F7 owns the profile push.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(person.name). @\(person.handle). \(person.wristbandCount) wristbands." +
            " \(person.mutualCount) mutual followers."
        )
        .accessibilityAction(named: "Follow") {
            // F7: follow action.
        }
    }

    private var initials: String {
        let words = person.name.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

// MARK: - SearchEmptyState

private struct SearchEmptyState: View {

    let query: String
    let vm: SearchResultsViewModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Text("Nothing for \u{201C}\(query)\u{201D}")
                    .wbType(.title)
                    .foregroundStyle(Color.wbInk)
                    .multilineTextAlignment(.center)

                Text("Check the spelling, try another tab, or request the show and we'll add it.")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .multilineTextAlignment(.center)
                    // 6pt top margin: V4Search line 58; off-grid, inline per spec
                    .padding(.top, 6)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "Nothing found for \(query). Check the spelling, try another tab," +
                " or request the show and we'll add it."
            )

            Button {
                Task { await vm.requestShow(query: query) }
            } label: {
                Text("Request this show")
                    .wbType(.body)
                    // Disabled while sending = Fill bg + Secondary text (wristband-ui; never opacity).
                    .foregroundStyle(vm.isRequestingShow ? Color.wbSecondary : Color.wbPaper)
                    .padding(.horizontal, Spacing.lg)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(vm.isRequestingShow ? Color.wbFill : Color.wbInk))
            }
            .buttonStyle(.plain)
            .disabled(vm.isRequestingShow)
            .padding(.top, Spacing.xl)
            .accessibilityLabel("Request this show, \(query)")
            .accessibilityHint(
                vm.isRequestingShow
                    ? "Sending…"
                    : "Sends the show name to our team."
            )
            .accessibilityValue(vm.isRequestingShow ? "Sending" : "")
        }
        .frame(maxWidth: .infinity)
        // 64pt top padding from the top of the scroll content area.
        // V4Search line 58; = 2 × Spacing.xxl (32pt each), inline per spec.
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

// MARK: - Event placeholder (for loading skeletons)

private extension Event {
    static let placeholder = Event(
        id: UUID(),
        name: "Event Name Placeholder",
        venueName: "Venue Name",
        venueCity: nil,
        startsAt: Date(timeIntervalSince1970: 1_743_811_200),
        year: 2026,
        source: "stub",
        sourceId: "placeholder"
    )
}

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
    func loggedEventIDs(in eventIDs: [UUID]) async throws -> Set<UUID> { loggedIDs }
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
        message: "Thanks — we'll look into it.",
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
