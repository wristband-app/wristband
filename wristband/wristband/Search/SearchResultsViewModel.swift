//
//  SearchResultsViewModel.swift
//  wristband
//
//  Observable view-model for the B03 search-results layout (F2-03).
//  F2-04 adds `requestShow(query:)`, `toast`, and `isRequestingShow`.
//
//  Ownership note: SearchResultsViewModel owns the single RecentSearchesStore
//  instance for the entire search sheet. B02 (SearchStartContent) reads
//  `resultsVM.recentSearches` so both modes share the same list.
//
//  No Supabase SDK import — data access goes through EventsStore, EventsReader,
//  WristbandsReader and EventRequestWriter protocol seams.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "SearchResultsViewModel")

// MARK: - SearchResultTab

/// The five segmented tabs shown above the results list in B03.
enum SearchResultTab: String, CaseIterable, Identifiable {
    case all, shows, tours, festivals, people

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all:       return "All"
        case .shows:     return "Shows"
        case .tours:     return "Tours"
        case .festivals: return "Festivals"
        case .people:    return "People"
        }
    }
}

// MARK: - SearchPersonStub

/// A placeholder person row used in the People section.
/// Real user profiles arrive in F7; this type is a dev-only stand-in.
struct SearchPersonStub: Identifiable {
    let id: UUID
    let name: String
    let handle: String       // without the @ prefix
    let wristbandCount: Int
    let mutualCount: Int

    /// Returns `true` when `query` (trimmed) appears anywhere in `name` or handle
    /// using a case-insensitive comparison. A leading `@` in the query is stripped
    /// before matching the handle so users can type `"ninak"` or `"@ninak"`.
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return false }
        let handleQuery = q.hasPrefix("@") ? String(q.dropFirst()) : q
        return name.lowercased().contains(q) || handle.lowercased().contains(handleQuery)
    }
}

extension [SearchPersonStub] {
    /// Single placeholder entry matching V4Search HTML line 51 (Nina Kaur / @ninak).
    /// F7 replaces this with real Supabase user queries.
    static let defaultPlaceholder: [SearchPersonStub] = [
        SearchPersonStub(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Nina Kaur",
            handle: "ninak",
            wristbandCount: 47,
            mutualCount: 3
        )
    ]
}

// MARK: - SearchResultsViewModel

/// State and logic for the B03 search-results layout.
///
/// Owns `RecentSearchesStore` for the whole sheet (see file header).
/// Injected dependencies enable deterministic unit tests without a Supabase connection.
@MainActor
@Observable
final class SearchResultsViewModel {

    // MARK: - Observed state

    /// Bound to the search TextField. Changes trigger `onQueryChange(_:)` via `.onChange`.
    var query: String = ""

    /// The active segmented tab; drives which sections are visible.
    var selectedTab: SearchResultTab = .all

    /// IDs of events the current user has already logged. Populated after each search.
    private(set) var loggedEventIDs: Set<UUID> = []

    /// Current toast to display. `nil` when no toast is visible.
    /// Read-write so the parent can pass `$resultsVM.toast` to `.wbToast(_:)`.
    var toast: WBToastContent?

    /// `true` while a show request is in-flight. Disables both Request pills.
    private(set) var isRequestingShow = false

    /// Set to push an event onto the NavigationStack owned by `SearchStartContent`.
    /// Cleared by NavigationStack when the destination view is dismissed.
    var pushedEvent: Event?

    /// When true, the pushed event opens with its Log sheet up (the row's Log pill).
    private(set) var logOnOpen = false

    // MARK: - Dependencies (let: shared references)

    let eventsStore: EventsStore
    let recentSearches: RecentSearchesStore
    private let wristbandsReader: any WristbandsReader
    private let placeholderPeople: [SearchPersonStub]
    private let eventRequestWriter: any EventRequestWriter

    // MARK: - Init

    /// - Parameters:
    ///   - eventsStore: Inject a stub-backed instance in tests. Defaults to a new `EventsStore`
    ///     created in the init body (MainActor context) so the default-value expression stays
    ///     nonisolated.
    ///   - recentSearches: Inject to share one instance across both B02 and B03. Defaults to a
    ///     new `RecentSearchesStore` created in the init body.
    ///   - wristbandsReader: Inject a stub in tests. Defaults to `SupabaseWristbandsReader`
    ///     created in the init body (same nonisolated-expression reason as the others).
    ///   - placeholderPeople: Defaults to `SearchPersonStub.defaultPlaceholder` assigned in the
    ///     init body (MainActor context).
    ///   - eventRequestWriter: Inject a stub in tests. Defaults to
    ///     `SupabaseEventRequestWriter` created in the init body (F2-04).
    init(
        eventsStore: EventsStore? = nil,
        recentSearches: RecentSearchesStore? = nil,
        wristbandsReader: (any WristbandsReader)? = nil,
        placeholderPeople: [SearchPersonStub]? = nil,
        eventRequestWriter: (any EventRequestWriter)? = nil
    ) {
        // All five dependencies are @MainActor-isolated (or call @MainActor-isolated code)
        // so they cannot be default parameter-value expressions. Create them here — the
        // init body runs on the main actor because the class is @MainActor.
        self.eventsStore = eventsStore ?? EventsStore()
        self.recentSearches = recentSearches ?? RecentSearchesStore()
        self.wristbandsReader = wristbandsReader ?? SupabaseWristbandsReader(
            client: SupabaseClientProvider.shared
        )
        self.placeholderPeople = placeholderPeople ?? [SearchPersonStub].defaultPlaceholder
        self.eventRequestWriter = eventRequestWriter ?? SupabaseEventRequestWriter(
            client: SupabaseClientProvider.shared
        )
    }

    // MARK: - Computed

    /// `true` when the trimmed query is non-empty.
    var hasQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Query change

    /// Called on every change to `query` (via the view's `.onChange` modifier).
    ///
    /// Runs the debounced search and then looks up the user's logged event IDs for
    /// the new result set. If the lookup throws, the prior `loggedEventIDs` is kept
    /// so every row falls back to its Log pill variant (false-negative, clears on
    /// next search).
    func onQueryChange(_ newValue: String) async {
        // `eventsStore.search` launches an internal task and returns immediately.
        // Await its completion so `eventsStore.results` is populated before we
        // look up logged IDs. If a newer call cancels the store task, awaitSearch()
        // returns quickly via the cancellation path.
        await eventsStore.search(query: newValue)
        await eventsStore.awaitSearch()
        guard !eventsStore.results.isEmpty else { return }
        let ids = eventsStore.results.map(\.id)
        do {
            let logged = try await wristbandsReader.loggedEventIDs(in: ids)
            // A slower lookup from an older keystroke must not overwrite a newer result set.
            guard ids == eventsStore.results.map(\.id) else { return }
            loggedEventIDs = logged
        } catch {
            logger.error("WristbandsReader.loggedEventIDs failed (keeping prior IDs): \(error)")
            // Keep prior loggedEventIDs — false-negative, clears on next successful query.
        }
    }

    // MARK: - Submit (Return key)

    /// Called when the user taps the keyboard Return key.
    /// Writes the trimmed query to `recentSearches`; keeps the keyboard and sheet open.
    func onSubmit() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.add(trimmed)
    }

    // MARK: - Select recent

    /// Called when the user taps a recent-search row in B02.
    /// Seeds the field, promotes the term in `recentSearches`, and triggers a search.
    func selectRecent(_ term: String) async {
        query = term
        recentSearches.add(term)
        await eventsStore.search(query: term)
    }

    // MARK: - Result opened

    /// Called when the user opens a result row (taps into event detail).
    /// Records the current query so "used this search" appears in Recent.
    /// `log: true` (the row's Log pill) opens the detail with its Log sheet up.
    func onResultOpened(_ event: Event, log: Bool = false) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            recentSearches.add(trimmed)
        }
        openEvent(event, log: log)
    }

    /// Pushes event detail without recording a search query. Called from Were-you-there rows.
    func openEvent(_ event: Event, log: Bool = false) {
        guard pushedEvent == nil else { return }
        logOnOpen = log
        pushedEvent = event
    }

    // MARK: - People filter

    /// Returns placeholder people whose name or handle matches `query`.
    func people(for query: String) -> [SearchPersonStub] {
        placeholderPeople.filter { $0.matches(query) }
    }

    // MARK: - Request this show (F2-04)

    /// Submits a show request for the given query.
    ///
    /// Trims whitespace from `query`; a whitespace-only string becomes `nil`.
    /// Sets `isRequestingShow = true` for the duration of the call (via `defer`)
    /// so both Request pills remain disabled until the writer resolves.
    /// Sets `toast` on success (`variant: .success`) and on failure (`variant: .error`).
    func requestShow(query: String?) async {
        let trimmed: String? = query
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { $0.isEmpty ? nil : $0 }

        isRequestingShow = true
        defer { isRequestingShow = false }

        do {
            try await eventRequestWriter.create(query: trimmed)
            toast = WBToastContent(
                message: "Thanks — we'll look into it.",
                variant: .success
            )
        } catch {
            logger.error("EventRequestWriter.create failed: \(error)")
            toast = WBToastContent(
                message: "We couldn't send your request. Please try again.",
                variant: .error
            )
        }
    }

    // MARK: - Empty-state predicate

    /// Returns `true` when the given tab has zero result rows and loading/error are clear.
    ///
    /// Tours and Festivals always show a stub row and never reach the empty state.
    func filteredEmptyState(for tab: SearchResultTab) -> Bool {
        guard !eventsStore.isLoading, eventsStore.lastError == nil else { return false }
        switch tab {
        case .shows:
            return eventsStore.results.isEmpty
        case .people:
            return people(for: query).isEmpty
        case .tours, .festivals:
            return false  // Always has the "No tours/festivals yet" stub row.
        case .all:
            return eventsStore.results.isEmpty && people(for: query).isEmpty
        }
    }
}
