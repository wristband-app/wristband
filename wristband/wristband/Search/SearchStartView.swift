//
//  SearchStartView.swift
//  wristband
//
//  Search sheet — hosts both B02 (start) and B03 (results) layouts (F2-02, F2-03).
//  Regions (top to bottom):
//    1. SearchField + Cancel row (non-scrolling header)
//    2. SearchTabBar (non-scrolling, shown only when hasQuery == true)
//    3. ScrollView:
//       — hasQuery == true  → SearchResultsContent (B03)
//       — hasQuery == false → Were-you-there / Recent / Browse / Can't find (B02)
//
//  F2-04 wires the Request button.
//  F3-01 wires result-row navigation.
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

    @FocusState private var fieldFocused: Bool
    @Namespace private var heroNamespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride
    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    /// AX sizes stack Cancel under the field so typed text keeps the full width (accessibility.md).
    private var headerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Non-scrolling header: SearchField + Cancel.
                searchFieldRow
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.md)

                // Tab bar: shown only in B03 mode, still non-scrolling.
                if resultsVM.hasQuery {
                    SearchTabBar(selectedTab: $resultsVM.selectedTab)
                        .padding(.top, Spacing.xs)
                        .transition(.opacity)
                }

                // Scrollable content — single ScrollView.
                ScrollView {
                    if resultsVM.hasQuery {
                        SearchResultsContent(vm: resultsVM, heroNamespace: heroNamespace)
                            .transition(.opacity)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            wereYouThereSection
                            recentSection
                            browseSection
                            cantFindSection
                        }
                        .padding(.horizontal, Spacing.lg)
                        .padding(.top, Spacing.xl)       // V4SearchStart: 22px
                        .padding(.bottom, Spacing.xxl + Spacing.xs)  // V4SearchStart: 40px
                        .transition(.opacity)
                    }
                }
                .wbAnimation(Motion.standard, value: resultsVM.hasQuery)
            }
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
        }
        // F2-04: toast overlays the full NavigationStack (B02 and B03 share one resultsVM).
        .wbToast($resultsVM.toast)
        .onChange(of: resultsVM.query) { _, newValue in
            Task { await resultsVM.onQueryChange(newValue) }
        }
        .task {
            // Auto-focus the field after the sheet entrance animation settles.
            // 200ms delay matches the username field's autofocus pattern (PROGRESS.md Decisions).
            try? await Task.sleep(for: .milliseconds(200))
            fieldFocused = true
        }
    }

    // MARK: - Header

    private var searchFieldRow: some View {
        headerLayout {
            SearchField(
                text: $resultsVM.query,
                isFocused: $fieldFocused,
                placeholder: "Shows, artists, venues, people"
            ) {
                Task { await resultsVM.onSubmit() }
            }

            Button {
                onCancel()
            } label: {
                Text("Cancel")
            }
            .buttonStyle(.wbTextInk)
            .accessibilityLabel("Cancel, close search")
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

            Text("Shows near you from the last few days")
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
                ForEach(0..<3, id: \.self) { index in
                    WereYouThereRow(
                        event: .placeholder,
                        isLogged: false,
                        relativeDay: "Placeholder"
                    )
                    .redacted(reason: .placeholder)

                    if index < 2 {
                        Color.wbHairline.frame(height: 1)
                    }
                }
            }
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
                ForEach(Array(vm.events.enumerated()), id: \.element.id) { index, event in
                    WereYouThereRow(
                        event: event,
                        isLogged: vm.isLogged(event),
                        relativeDay: vm.relativeDay(for: event.startsAt),
                        onOpen: { resultsVM.openEvent(event) },
                        onLog: { resultsVM.openEvent(event, log: true) }
                    )
                    // F3-01b: mark row as the zoom transition source.
                    .matchedTransitionSource(id: event.id, in: heroNamespace)

                    if index < vm.events.count - 1 {
                        Color.wbHairline.frame(height: 1)
                    }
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
                    .wbType(.overline)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.section)

                VStack(spacing: 0) {
                    let terms = Array(recents.recent.prefix(5).enumerated())
                    ForEach(terms, id: \.element) { index, term in
                        RecentSearchRow(term: term) {
                            Task { await resultsVM.selectRecent(term) }
                        }

                        if index < terms.count - 1 {
                            Color.wbHairline.frame(height: 1)
                        }
                    }
                }
                .padding(.top, Spacing.xxs)
            }
        }
    }

    // MARK: - Browse section

    private var browseSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Browse")
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.section)

            HStack(spacing: Spacing.xs) {
                ForEach(["Tours", "Festivals", "Venues", "Friends"], id: \.self) { label in
                    BrowseChip(label: label)
                }
            }
            .padding(.top, Spacing.xs)
        }
    }

    // MARK: - Can't find section

    private var cantFindSection: some View {
        CantFindCard(vm: resultsVM)
            .padding(.top, Spacing.section)
    }
}

// MARK: - WereYouThereRow

private struct WereYouThereRow: View {

    let event: Event
    let isLogged: Bool
    let relativeDay: String
    var onOpen: () -> Void = {}
    var onLog: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        Button {
            onOpen()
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

                    Text("\(event.venueName) · \(relativeDay)")
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                Button {
                    onLog()
                } label: {
                    Text("Log")
                }
                .buttonStyle(WBPillButtonStyle(.orange))
                .fixedSize()
            }
            .padding(.vertical, Spacing.xs)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(event.name). \(event.venueName). \(relativeDay). " +
            (isLogged ? "Already logged." : "Not logged.")
        )
        .accessibilityHint("Double tap to open show details.")
        .accessibilityAction(named: "Log") {
            onLog()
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

// MARK: - BrowseChip

private struct BrowseChip: View {

    let label: String

    var body: some View {
        Text(label)
            .wbType(.pillLabel)
            .foregroundStyle(Color.wbInk)
            .padding(.horizontal, Spacing.md)
            .frame(height: 34)
            .background(Capsule().fill(Color.wbFill))
    }
}

// MARK: - CantFindCard

private struct CantFindCard: View {

    let vm: SearchResultsViewModel

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Can't find a show?")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbInk)

                Text("Request it and we'll add it from our sources.")
                    .wbType(.caption)
                    .foregroundStyle(Color.wbInkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Button {
                Task { await vm.requestShow(query: nil) }
            } label: {
                Text("Request")
                    .wbType(.meta)
                    // Disabled: secondary text. The pill stays Paper because a Fill pill
                    // would vanish on this Fill card (exception to "disabled = Fill bg").
                    .foregroundStyle(vm.isRequestingShow ? Color.wbSecondary : Color.wbInkMuted)
                    .padding(.horizontal, Spacing.sm)
                    .frame(height: WBPillButtonStyle.visualHeight)
                    .background(Capsule().fill(Color.wbPaper))
                    // Extend the tap target to 44pt without changing the 36pt visual.
                    .padding(.vertical, (WBPillButtonStyle.hitAreaHeight - WBPillButtonStyle.visualHeight) / 2)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(vm.isRequestingShow)
            .fixedSize()
            .accessibilityLabel("Request this show")
            .accessibilityHint(
                vm.isRequestingShow
                    ? "Sending…"
                    : "Sends a request to our team."
            )
            .accessibilityValue(vm.isRequestingShow ? "Sending" : "")
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: Radius.poster, style: .continuous)
                .fill(Color.wbFill)
        )
    }
}

// MARK: - Event placeholder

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
    func loggedEventIDs(in eventIDs: [UUID]) async throws -> Set<UUID> { loggedIDs }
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
        message: "Thanks — we'll look into it.",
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
