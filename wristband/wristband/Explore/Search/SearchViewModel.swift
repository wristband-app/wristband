//
//  SearchViewModel.swift
//  wristband
//
//  The F-SEARCH mode machine behind the Explore search bar (design/v7/search/SEARCH_SPEC.md §1). The
//  transition table is a pure function, so it is tested pair by pair. The view model owns the query and the
//  field's focus, and exposes the flags the view needs: Cancel, the wash over the map, the hidden filter row
//  and the hidden tab bar. It also owns what the two cards show: the typeahead (a 200 ms debounced, cancellable
//  `search_suggest` request whose previous rows stay on screen until the next ones arrive), the suggested
//  artists and the recents. Picking a show or venue is Explore's job, so this only enters results for an artist:
//  `artistResults` exists from that pick until Cancel or another pick, and `onResultsChange` tells Explore.
//

import CoreLocation
import Foundation
import Observation
import OSLog

enum SearchMode: Hashable, Sendable {
    case idle, suggest, typing
    case results(artistID: UUID)
}

enum SearchEvent: Hashable, Sendable {
    case focused(queryIsEmpty: Bool)
    case unfocused
    /// `isEmpty` is true when the trimmed query is empty.
    case queryChanged(isEmpty: Bool)
    case artistPicked(UUID)
    case cancelled
}

extension SearchMode {

    /// The §1 table. Pairs the spec leaves open follow the slice 2 plan: unfocusing suggest goes idle, unfocusing
    /// typing or results keeps the mode, and text changes in idle are ignored.
    func next(on event: SearchEvent) -> SearchMode {
        switch (self, event) {
        case (_, .cancelled): .idle
        case (_, .artistPicked(let id)): .results(artistID: id)
        case (.idle, .focused(let queryIsEmpty)): queryIsEmpty ? .suggest : .typing
        case (.idle, _): .idle
        case (.suggest, .unfocused): .idle
        case (.suggest, .focused): .suggest
        case (.typing, .focused), (.typing, .unfocused): .typing
        case (.results, .focused): .typing
        case (.results, .unfocused): self
        case (.suggest, .queryChanged(let isEmpty)), (.typing, .queryChanged(let isEmpty)), (.results, .queryChanged(let isEmpty)):
            isEmpty ? .suggest : .typing
        }
    }
}

/// What a settled typeahead response answers: the trimmed text, the scope and whether it is the full search.
struct TypeaheadKey: Hashable, Sendable {
    let text: String
    let scope: SearchScope
    let expanded: Bool
}

@MainActor @Observable
final class SearchViewModel {

    private(set) var mode: SearchMode = .idle

    var query = "" {
        didSet {
            guard oldValue != query else { return }
            send(.queryChanged(isEmpty: queryIsEmpty))
            isExpanded = false
            refreshTypeahead(debounce: true)
        }
    }

    /// Mirrors the view's `@FocusState` both ways: the view writes it on focus changes, and `cancel()` and
    /// `pickArtist(_:)` write it to drop the keyboard.
    var isFieldFocused = false {
        didSet {
            guard oldValue != isFieldFocused else { return }
            send(isFieldFocused ? .focused(queryIsEmpty: queryIsEmpty) : .unfocused)
        }
    }

    var scope: SearchScope = .artists {
        didSet {
            guard oldValue != scope else { return }
            // The full search survives a scope change: the card stays up and fetches the new scope's 20 rows.
            refreshTypeahead(debounce: false)
        }
    }

    /// The last settled response, in server order.
    private(set) var hits: [SearchHit] = []
    /// What `hits` answers; nil until the first response.
    private(set) var hitsKey: TypeaheadKey?
    private(set) var typeaheadState: LoadState = .idle
    /// "Search “q”" or Return ran the full search: up to 20 rows, and shows from anywhere.
    private(set) var isExpanded = false
    private(set) var suggested: [SuggestedArtist] = []
    private(set) var suggestedState: LoadState = .idle
    let recents: RecentSearchesStore
    /// The picked artist's results, from the pick until Cancel, another pick, or a show or venue pick (Explore cancels
    /// the search first). Replacing it cancels the old one's requests.
    private(set) var artistResults: ArtistResultsViewModel? {
        didSet {
            oldValue?.cancelTasks()
            onResultsChange?()
        }
    }
    var onResultsChange: (() -> Void)?
    /// Read by tests to wait for a request to settle.
    private(set) var typeaheadTask: Task<Void, Never>?
    /// Bumped once per settled response for a new key; the card announces the count on it.
    private(set) var hitsAnnouncementTrigger = 0
    /// More shows for the full search (Explore's `explore_search`, which finds past and far-away shows).
    /// A failure here only drops those rows.
    /// Nil means "not asked" (the text is too short for that RPC), which isn't an answer.
    var extraShows: (@MainActor (String) async throws -> [SearchHit]?)?

    private let repository: any SearchRepository
    /// The user's city and country, for the groups in an artist's results.
    var locateHome: () async -> HomePlace? = { nil }

    private let debounce: Duration
    private let nearPoint: () -> CLLocationCoordinate2D?
    private let now: () -> Date
    private let calendar: Calendar
    private var scheduledKey: TypeaheadKey?

    init(
        repository: any SearchRepository, recents: RecentSearchesStore? = nil,
        debounce: Duration = .milliseconds(200), nearPoint: @escaping () -> CLLocationCoordinate2D? = { nil },
        now: @escaping () -> Date = { Date() }, calendar: Calendar = .current
    ) {
        self.repository = repository
        self.recents = recents ?? RecentSearchesStore(key: RecentSearchesStore.mapDefaultsKey)
        self.debounce = debounce
        self.nearPoint = nearPoint
        self.now = now
        self.calendar = calendar
    }

    var showsCancel: Bool { mode != .idle }
    /// Hidden in every mode but idle. The row keeps its space, so the top band never changes height.
    var hidesFilterRow: Bool { mode != .idle }
    var showsWash: Bool { isFieldFocused }
    var hidesTabBar: Bool { isFieldFocused }

    // MARK: Cards

    var showsSuggestCard: Bool { mode == .suggest }
    /// A pan or pin tap unfocuses the field and hides the card; tapping the field brings it back.
    var showsTypeaheadCard: Bool { mode == .typing && (isFieldFocused || isExpanded) }
    var showsCard: Bool { showsSuggestCard || showsTypeaheadCard }
    /// The suggestions stay until there is enough text to search, so the first letter doesn't empty the card.
    var showsSuggestions: Bool { !isLongEnough }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var queryIsEmpty: Bool { trimmedQuery.isEmpty }
    private var isLongEnough: Bool { trimmedQuery.count >= SearchConstants.minimumQueryLength }
    private var currentKey: TypeaheadKey { TypeaheadKey(text: trimmedQuery, scope: scope, expanded: isExpanded) }

    /// Server order, filtered by the scope at once. The full search lists shows after artists and venues.
    var visibleHits: [SearchHit] {
        let scoped = hits.filter(scope.matches)
        guard isExpanded else { return Array(scoped.prefix(SearchConstants.suggestLimit)) }
        let ordered = scoped.filter { $0.kind != .show || $0.isUnderArtist } + scoped.filter { $0.kind == .show && !$0.isUnderArtist }
        return Array(ordered.prefix(SearchConstants.expandedLimit))
    }

    var showsNoMatches: Bool {
        // Switching scope hides the old rows of the other kinds; until the new answer arrives that is loading, not empty.
        let waitingForScope = typeaheadState == .loading && hitsKey?.scope != scope
        return hitsKey != nil && visibleHits.isEmpty && typeaheadState != .failed && isLongEnough && !waitingForScope
    }

    var isFirstLoad: Bool { typeaheadState == .loading && visibleHits.isEmpty && !showsNoMatches && isLongEnough }
    var showsSearchRow: Bool { !isExpanded && isLongEnough && !showsNoMatches && typeaheadState != .failed }
    var recentRows: [String] { Array(recents.recent.prefix(3)) }
    var trimmedText: String { trimmedQuery }

    // MARK: Actions

    func cancel() {
        artistResults = nil
        send(.cancelled)
        query = ""
        isFieldFocused = false
        resetTypeahead()
        scope = .artists
    }

    func clear() {
        query = ""
    }

    /// The query goes first: its change event lands in suggest or typing, and results must come last.
    func pickArtist(_ artist: ArtistRef) {
        query = artist.name
        send(.artistPicked(artist.id))
        resetTypeahead()
        isFieldFocused = false
        recents.add(artist.name)
        artistResults = ArtistResultsViewModel(
            artist: artist, repository: repository, nearPoint: nearPoint, locateHome: locateHome, now: now, calendar: calendar
        )
    }

    /// A recent row: refills the field and keeps the keyboard up.
    func useRecent(_ term: String) {
        query = term
        isFieldFocused = true
    }

    func clearRecents() {
        recents.clear()
    }

    func retryTypeahead() {
        // When the 5-row request fails (`search_suggest` not deployed), the full search can still answer.
        if typeaheadState == .failed, !isExpanded { return expandFullSearch() }
        scheduledKey = nil
        refreshTypeahead(debounce: false)
    }

    /// Return or the "Search “q”" row. The first artist among the hits opens its results; without one, the
    /// full search runs (20 rows, shows from anywhere) and the keyboard drops.
    func submit() {
        guard mode == .typing, isLongEnough else { return }
        if typeaheadState == .failed, !isExpanded { return expandFullSearch() }
        let key = currentKey
        if hitsKey == key, typeaheadState == .loaded {
            decideSubmit()
            return
        }
        // A pending debounce or an older answer: fetch the current key now, then decide.
        typeaheadTask?.cancel()
        scheduledKey = key
        typeaheadState = .loading
        typeaheadTask = Task {
            await fetch(key)
            guard !Task.isCancelled else { return }
            if typeaheadState == .failed, !key.expanded { return expandFullSearch() }
            guard typeaheadState == .loaded else { return }
            decideSubmit()
        }
    }

    private func decideSubmit() {
        if let artist = visibleHits.first(where: { $0.kind == .artist })?.artistRef {
            pickArtist(artist)
            return
        }
        expandFullSearch()
    }

    /// No artist answers the text, so the full search also looks through shows and venues.
    private func expandFullSearch() {
        isExpanded = true
        isFieldFocused = false
        if scope == .artists { scope = .all }
        refreshTypeahead(debounce: false)
    }

    func loadSuggestedArtists() async {
        guard suggestedState == .idle || suggestedState == .failed else { return }
        suggestedState = .loading
        let point = nearPoint()
        do {
            suggested = try await repository.suggestedArtists(
                limit: SearchConstants.suggestedArtistsLimit, nearLatitude: point?.latitude, nearLongitude: point?.longitude
            )
            suggestedState = .loaded
        } catch {
            // The card's task is cancelled when it goes away; that isn't a failure and should load again next time.
            if Task.isCancelled || error is CancellationError {
                suggestedState = .idle
            } else {
                suggestedState = .failed
                exploreLogger.error("Suggested artists failed: \(error)")
            }
        }
    }

    // MARK: Typeahead

    private func send(_ event: SearchEvent) {
        let previous = mode
        mode = mode.next(on: event)
        // Focusing with text, refilling a recent or refocusing in results all land in typing and fetch at once.
        if mode == .typing, previous != .typing { refreshTypeahead(debounce: false) }
    }

    private func resetTypeahead() {
        typeaheadTask?.cancel()
        typeaheadTask = nil
        scheduledKey = nil
        hits = []
        hitsKey = nil
        isExpanded = false
        typeaheadState = .idle
    }

    /// Cancels what is in flight and schedules the current key. Under two characters nothing is requested.
    /// The previous rows stay while the new request runs.
    private func refreshTypeahead(debounce shouldDebounce: Bool) {
        guard mode == .typing else {
            typeaheadTask?.cancel()
            scheduledKey = nil
            return
        }
        let key = currentKey
        guard key != scheduledKey else { return }
        scheduledKey = key
        typeaheadTask?.cancel()
        guard isLongEnough else {
            hits = []
            hitsKey = nil
            typeaheadState = .idle
            return
        }
        typeaheadState = .loading
        let wait = shouldDebounce ? debounce : .zero
        typeaheadTask = Task {
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled else { return }
            await fetch(key)
        }
    }

    private func fetch(_ key: TypeaheadKey) async {
        let point = nearPoint()
        let query = SearchSuggestQuery(
            text: key.text, limit: key.expanded ? SearchConstants.expandedLimit : SearchConstants.suggestLimit,
            kinds: key.scope.kinds, nearLatitude: point?.latitude, nearLongitude: point?.longitude
        )
        var suggestError: Error?
        var found: [SearchHit] = []
        do {
            found = try await repository.suggest(query)
        } catch {
            suggestError = error
        }
        guard !Task.isCancelled else { return }
        var extra: [SearchHit]?
        if key.expanded, key.scope == .all || key.scope == .shows, let extraShows {
            do {
                extra = try await extraShows(key.text)
            } catch {
                exploreLogger.error("Full search shows failed: \(error)")
            }
            guard !Task.isCancelled else { return }
        }
        // The full search still answers from `explore_search` when `search_suggest` isn't deployed.
        if let suggestError, extra == nil {
            typeaheadState = .failed
            exploreLogger.error("Search suggestions failed: \(suggestError)")
            return
        }
        let cityHits = await artistInCity(key, found: found)
        guard !Task.isCancelled else { return }
        var known = Set<String>()
        let merged = (cityHits + found + (extra ?? [])).filter { known.insert($0.id).inserted }
        if key != hitsKey { hitsAnnouncementTrigger += 1 }
        hits = merged
        hitsKey = key
        typeaheadState = .loaded
    }

    /// "daniel caesar edmonton": the artist, then their shows in that city. Empty when the text isn't an artist
    /// and a city; a failure only drops these rows.
    private func artistInCity(_ key: TypeaheadKey, found: [SearchHit]) async -> [SearchHit] {
        // Still typing an artist's own name: "the w" is The Weeknd, not The in Winnipeg.
        guard key.text.contains(" "),
              !found.contains(where: { $0.kind == .artist && ArtistCity.isPrefix(key.text, of: $0.title) }) else { return [] }
        let point = nearPoint()
        do {
            guard let artist = try await repository.artist(leading: key.text),
                  let city = ArtistCity.remainder(of: key.text, after: artist.name) else { return [] }
            // shortcut: `artist_shows` stops at the newest 500 dates; filter by city in SQL if older ones go missing.
            let shows = ArtistCity.shows(
                try await repository.artistShows(ArtistShowsQuery(
                    artistID: artist.id, nearLatitude: point?.latitude, nearLongitude: point?.longitude
                )), in: city
            )
            guard !shows.isEmpty else { return [] }
            let limit = (key.expanded ? SearchConstants.expandedLimit : SearchConstants.suggestLimit) - 1
            return [ArtistCity.hit(for: artist)] + shows.prefix(limit).map { ArtistCity.hit(for: $0, artist: artist) }
        } catch {
            if !Task.isCancelled { exploreLogger.error("Artist and city search failed: \(error)") }
            return []
        }
    }
}
