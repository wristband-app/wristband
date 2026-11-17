//
//  SearchStartView.swift
//  wristband
//
//  Search-start sheet (B02) — the first screen users see when they tap the
//  orange (+) button. Reproduces V4SearchStart.dc.html 1:1.
//
//  Regions (top to bottom):
//    1. Fake search field + Cancel row (non-scrolling header)
//    2. "Were you there?" section — recent events ± logged indicator
//    3. "RECENT" section — persisted search terms (hidden when empty)
//    4. "BROWSE" section — static category chips (inert in F2-02)
//    5. "Can't find a show?" card — request CTA (inert until F2-04)
//
//  F2-03 replaces the fake field with a live TextField and wires Recent rows.
//  F4    wires the Log pill taps.
//  F2-04 wires the Request button.
//

import SwiftUI

// MARK: - SearchStartView

/// Root view for the search-start sheet.
///
/// Owns the view-model and recent-searches store for the duration of the sheet
/// presentation. Dismissing and reopening re-creates both and re-fetches.
/// Content is extracted into `SearchStartContent` for preview injection.
struct SearchStartView: View {

    @Environment(\.dismiss) private var dismiss

    @State private var vm = SearchStartViewModel()
    @State private var recents = RecentSearchesStore()

    var body: some View {
        SearchStartContent(vm: vm, recents: recents, onCancel: { dismiss() })
            .task { await vm.load() }
    }
}

// MARK: - SearchStartContent

/// Layout and presentation for the search-start sheet.
/// Accepts injected vm and recents so previews can pass in stub-backed instances.
struct SearchStartContent: View {

    let vm: SearchStartViewModel
    let recents: RecentSearchesStore
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Non-scrolling header: fake search field + Cancel button.
                SearchStartFakeFieldRow(onCancel: onCancel)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xxs)

                // Scrollable content — single ScrollView, no .ignoresSafeArea.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        wereYouThereSection
                        recentSection
                        browseSection
                        cantFindSection
                    }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xl)      // ~22pt, V4SearchStart: 22px top padding
                    .padding(.bottom, Spacing.xxl + Spacing.xs)  // V4SearchStart: 40px bottom padding
                }
            }
            .background(Color.wbPaper)
            .toolbar(.hidden, for: .navigationBar)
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
            // Skeleton: three redacted rows so AX5 layout and row spacing are preserved.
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
                        relativeDay: vm.relativeDay(for: event.startsAt)
                    )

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
                        RecentSearchRow(term: term)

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

            // Browse chips are inert in F2-02; wire in a later ticket.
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
        CantFindCard()
            .padding(.top, Spacing.section)
    }
}

// MARK: - SearchStartFakeFieldRow

/// Non-interactive styled search field row + Cancel button.
/// The search bar is a visual placeholder until F2-03 replaces it with a live TextField.
private struct SearchStartFakeFieldRow: View {

    let onCancel: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// AX sizes stack vertically instead of wrapping mid-word (accessibility.md).
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        layout {
            fakeField
            cancelButton
        }
    }

    private var fakeField: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.wbInk)
                .accessibilityHidden(true)

            // Orange cursor bar — matches V4SearchStart line 25 (2px wide × 20px tall).
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color.wbOrange)
                .frame(width: 2, height: 20)
                .accessibilityHidden(true)

            Text("Shows, artists, venues")
                .wbType(.headline)
                .foregroundStyle(Color.wbSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.xs : 0)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .fill(Color.wbFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .strokeBorder(Color.wbInk, lineWidth: 1.5)
        )
        // F2-03: replace this element with a live TextField and remove the cursor bar overlay.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Search shows, artists or venues")
        .accessibilityHint("Double tap to type a search")
        .accessibilityAddTraits(.isButton)
    }

    private var cancelButton: some View {
        Button {
            onCancel()
        } label: {
            Text("Cancel")
        }
        .buttonStyle(.wbTextInk)
        .accessibilityLabel("Cancel, close search")
    }
}

// MARK: - WereYouThereRow

/// A single row in the "Were you there?" section.
private struct WereYouThereRow: View {

    let event: Event
    let isLogged: Bool
    let relativeDay: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// AX sizes stack vertically instead of wrapping mid-word (accessibility.md).
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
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
                // F4: wire log / collect flow
            } label: {
                Text("Log")
            }
            .buttonStyle(WBPillButtonStyle(orange: true))
            // The title column has layoutPriority(1); without this the pill is squeezed to zero label width.
            .fixedSize()
        }
        .padding(.vertical, Spacing.xs)
        // VoiceOver: combine row into one element; Log is a custom action.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(event.name). \(event.venueName). \(relativeDay). " +
            (isLogged ? "Already logged." : "Not logged.")
        )
        .accessibilityAction(named: "Log") {
            // F4: wire log / collect flow
        }
    }
}

// MARK: - RecentSearchRow

/// A single row in the "RECENT" section.
private struct RecentSearchRow: View {

    let term: String

    var body: some View {
        Button {
            // F2-03: push a results screen seeded with this term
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

/// A single inert chip in the "BROWSE" section.
/// Plain Text with capsule background — no interaction in F2-02.
private struct BrowseChip: View {

    let label: String

    var body: some View {
        Text(label)
            .wbType(.pillLabel)
            .foregroundStyle(Color.wbInk)
            .padding(.horizontal, Spacing.md)
            .frame(height: 34)
            .background(Capsule().fill(Color.wbFill))
        // No .isButton trait — chips are not interactive in F2-02.
    }
}

// MARK: - CantFindCard

/// "Can't find a show?" card at the bottom of the scroll view.
/// Matches V4SearchStart lines 54–57: 16pt corner-radius wbFill card.
private struct CantFindCard: View {

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                // wbInkMuted (#4A4A55) is an exact match for the HTML's color: #4A4A55.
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
                // F2-04: wire request-this-show insert
            } label: {
                Text("Request")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbInkMuted)  // HTML inherits #4A4A55
                    .padding(.horizontal, Spacing.sm)
                    .frame(height: WBPillButtonStyle.visualHeight)
                    .background(Capsule().fill(Color.wbPaper))
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel("Request this show")
            .accessibilityHint("Deferred until F2-04.")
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
    /// Placeholder event for `.redacted(reason: .placeholder)` loading skeletons.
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
        try await Task.sleep(for: .seconds(60))
        return []
    }
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] {
        try await Task.sleep(for: .seconds(60))
        return []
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

// MARK: - Previews

#Preview("SearchStartView · default") {
    let vm = SearchStartViewModel(
        eventsReader: PreviewEventsReader(events: [previewEvent1, previewEvent2, previewEvent3]),
        wristbandsReader: PreviewWristbandsReader(loggedIDs: [previewEvent1.id]),
        now: { previewNow }
    )
    let recents = RecentSearchesStore(defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.default"))
    SearchStartContent(vm: vm, recents: recents, onCancel: {})
        .task { await vm.load() }
}

#Preview("SearchStartView · loading") {
    let vm = SearchStartViewModel(
        eventsReader: PreviewHangingEventsReader(),
        wristbandsReader: PreviewWristbandsReader(loggedIDs: [])
    )
    let recents = RecentSearchesStore(defaults: makePreviewDefaults(suite: "preview.b02.loading"))
    SearchStartContent(vm: vm, recents: recents, onCancel: {})
        .task { await vm.load() }
}

#Preview("SearchStartView · error") {
    let vm = SearchStartViewModel(
        eventsReader: PreviewErrorEventsReader(),
        wristbandsReader: PreviewWristbandsReader(loggedIDs: [])
    )
    let recents = RecentSearchesStore(defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.error"))
    SearchStartContent(vm: vm, recents: recents, onCancel: {})
        .task { await vm.load() }
}

#Preview("SearchStartView · empty events, no recents") {
    let vm = SearchStartViewModel(
        eventsReader: PreviewEventsReader(events: []),
        wristbandsReader: PreviewWristbandsReader(loggedIDs: [])
    )
    let recents = RecentSearchesStore(defaults: makePreviewDefaults(suite: "preview.b02.empty"))
    SearchStartContent(vm: vm, recents: recents, onCancel: {})
        .task { await vm.load() }
}

#Preview("SearchStartView · AX5") {
    let vm = SearchStartViewModel(
        eventsReader: PreviewEventsReader(events: [
            previewEvent1,
            Event(id: UUID(), name: "Night Fever at Rogers Place with a Very Long Name",
                  venueName: "Rogers Place — Edmonton, AB", venueCity: "Edmonton",
                  startsAt: previewNow.addingTimeInterval(-86400), year: 2026, source: "test", sourceId: "ax1")
        ]),
        wristbandsReader: PreviewWristbandsReader(loggedIDs: [previewEvent1.id]),
        now: { previewNow }
    )
    let recents = RecentSearchesStore(defaults: makePreviewDefaultsWithTerms(suite: "preview.b02.ax5"))
    SearchStartContent(vm: vm, recents: recents, onCancel: {})
        .task { await vm.load() }
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("SearchStartView · Reduce Motion") {
    let vm = SearchStartViewModel(
        eventsReader: PreviewEventsReader(events: [previewEvent1]),
        wristbandsReader: PreviewWristbandsReader(loggedIDs: []),
        now: { previewNow }
    )
    let recents = RecentSearchesStore(defaults: makePreviewDefaults(suite: "preview.b02.rm"))
    SearchStartContent(vm: vm, recents: recents, onCancel: {})
        .task { await vm.load() }
        .environment(\.wbReduceMotion, true)
}
