//
//  ExploreViewModel.swift
//  wristband
//
//  State for Explore (issues #154, #155): camera, selection, pins, the panel detent and filters,
//  and the debounced, cancellable, 60 s cached refetch of `explore_events` for the visible
//  region. A filter change refetches at once, so pins and cards change together. The search
//  suggestions (issue #171) have their own debounced, cached task, so camera moves never cancel them;
//  a tapped suggestion outside the loaded area is pinned into `events` until the area catches up.
//

import CoreLocation
import MapKit
import Observation
import OSLog
import SwiftUI

let exploreLogger = Logger(subsystem: "com.wristband.wristband", category: "explore")

// MARK: - ExploreGeocoder

/// Turns a city name into a coordinate on-device. `CLGeocoder` is deprecated in iOS 26.
enum ExploreGeocoder {
    static func coordinate(for city: String) async -> CLLocationCoordinate2D? {
        guard let request = MKGeocodingRequest(addressString: city) else { return nil }
        return try? await request.mapItems.first?.location.coordinate
    }
}

// MARK: - ExploreViewModel

@MainActor
@Observable
final class ExploreViewModel {

    enum Status: Equatable { case none, loading, empty, failed }

    static let edmontonCenter = CLLocationCoordinate2D(latitude: 53.5461, longitude: -113.4938)
    static let edmontonRegion = MKCoordinateRegion(
        center: edmontonCenter, span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.2)
    )
    private static let cityLatitudeSpan = 0.12
    private static let cityLongitudeSpan = 0.2

    // MARK: State

    var position: MapCameraPosition = .userLocation(fallback: .region(ExploreViewModel.edmontonRegion))
    var selectedEventID: UUID? {
        didSet {
            guard oldValue != selectedEventID else { return }
            if selectedEventID != pinnedEvent?.id { pinnedEvent = nil }
            rebuildMapItems()
        }
    }
    /// Bound to `.wbToast` in `ExploreView`.
    var toast: WBToastContent?
    /// The push target of the Friends going list.
    var friendsGoingEvent: ExploreEvent?
    /// Bumped when "I'm going" turns on; `ExploreView` plays `Haptics.going()` on it.
    private(set) var goingHapticTrigger = 0
    var panelDetent: ExplorePanelDetent = .middle
    private(set) var filters = ExploreFilters()
    private(set) var hasUserLocation = false
    private(set) var events: [ExploreEvent] = [] {
        didSet { rebuildMapItems() }
    }
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var didFail = false
    /// Bumped when the first result for a changed search term applies; `ExploreView` announces it.
    private(set) var searchAnnouncementTrigger = 0
    private var announceNextResult = false
    /// True while a debounced fetch is waiting out its delay, so Return flushes only that.
    private var debouncePending = false
    /// The dropdown under the search field. The view decides when it is on screen (field focused).
    private(set) var suggestions: ExploreSuggestions = .hidden
    /// Bumped each time suggestions apply; `ExploreView` announces `suggestionsAnnouncement` on it.
    private(set) var suggestionsAnnouncementTrigger = 0
    /// A tapped suggestion that the area results don't hold yet. Merged into `events` by `apply`.
    private var pinnedEvent: ExploreEvent?
    /// The term the current `events` were fetched with; the empty copy names this, not the live field.
    private var resultsText = ""

    /// The search bar's mode, query and focus. `ExploreView` forwards its query to `searchText`.
    let search = SearchViewModel()

    /// Cancel: back to idle with the query cleared. The Explore pins are untouched.
    func cancelSearch() {
        search.cancel()
    }

    /// Bound to the search field. Edits go to `filters.text` (trimmed) and refetch.
    var searchText = "" {
        didSet { if oldValue != searchText { searchTextChanged() } }
    }

    /// The map view's width in points, set by `ExploreView`. Zero until measured.
    var mapWidth: CGFloat = 0 {
        didSet { if oldValue != mapWidth { rebuildMapItems() } }
    }
    /// The venue list for a stacked cluster, shown in the panel.
    private(set) var stack: ExploreStack?
    private(set) var locationAccess: ExploreLocationAccess

    /// Pins and clusters for the visible region. The selected event is never clustered: it is its own
    /// pin, last, so it draws on top. Without a region or a width every event is a plain pin.
    /// Stored, not computed: clustering is too costly to rerun on every redraw (panel drags redraw
    /// the map each frame), so it is rebuilt only when one of its inputs changes.
    private(set) var mapItems: [ExploreMapItem] = []

    private func rebuildMapItems() {
        let selected = selectedEvent
        let others = selected == nil ? events : events.filter { $0.id != selected?.id }
        var items: [ExploreMapItem]
        if let lastRegion, mapWidth > 0 {
            items = clusterEngine.items(for: others, region: lastRegion, viewWidth: mapWidth)
        } else {
            items = others.map { .event($0) }
        }
        if let selected { items.append(.event(selected)) }
        mapItems = items
    }

    /// The cards: the stack's events in stack order, or every event.
    var listEvents: [ExploreEvent] {
        guard let stack else { return events }
        return stack.eventIDs.compactMap { id in events.first { $0.id == id } }
    }

    var showsLocationRow: Bool { locationAccess != .allowed && stack == nil }

    var status: Status {
        if didFail && !isLoading { return .failed }
        if isLoading && events.isEmpty { return .loading }
        if hasLoaded && events.isEmpty { return .empty }
        return .none
    }

    var selectedEvent: ExploreEvent? { events.first { $0.id == selectedEventID } }

    var showsMapButton: Bool { panelDetent == .full && selectedEventID == nil }
    var isRefreshing: Bool { isLoading && !events.isEmpty }

    /// The header and peek text.
    var countText: String {
        if didFail && events.isEmpty && !isLoading { return "Couldn't load events" }
        if !hasLoaded { return "Finding events…" }
        if events.count >= ExploreQuery.defaultLimit { return "\(ExploreQuery.defaultLimit)+ events in this area" }
        return events.count == 1 ? "1 event in this area" : "\(events.count) events in this area"
    }

    var emptyTitle: String {
        resultsText.isEmpty ? "No events here yet" : "No matches for “\(resultsText)”"
    }

    var emptyMessage: String {
        resultsText.isEmpty
            ? "Try another filter, or zoom out on the map."
            : "Check the spelling, try another filter, or zoom out on the map."
    }

    /// What VoiceOver hears once results for a changed term apply.
    var searchAnnouncement: String { status == .empty ? emptyTitle : countText }

    /// "3 matching events", "1 matching event" or the no-match line. Empty while hidden.
    var suggestionsAnnouncement: String {
        switch suggestions {
        case .hidden: ""
        case .results(let rows): rows.count == 1 ? "1 matching event" : "\(rows.count) matching events"
        case .noMatches(let term): "No events match “\(term)”"
        }
    }

    /// Read by tests to wait for a fetch to settle.
    private(set) var refetchTask: Task<Void, Never>?
    /// The pending suggestions fetch. Read by tests.
    private(set) var suggestTask: Task<Void, Never>?
    /// The latest RSVP or save write. Read by tests.
    private(set) var writeTask: Task<Void, Never>?

    // MARK: Dependencies

    let repository: any ExploreRepository
    private let geocode: @Sendable (String) async -> CLLocationCoordinate2D?
    private let makeLocationSession: () -> AnyObject?
    private let debounce: Duration
    private let cacheLifetime: TimeInterval
    private let now: () -> Date
    let calendar: Calendar
    private let userLocation: () -> CLLocationCoordinate2D?
    private let savedEvents: any SavedEventsClient
    private let clusterEngine: any ClusterEngine
    private let readLocationAccess: () -> ExploreLocationAccess

    private var rsvpInFlight: Set<UUID> = []
    private var saveInFlight: Set<UUID> = []
    /// Optimistic values a refetch must not overwrite. `settledAfter` is `fetchGeneration` when the write
    /// finished (nil while in flight); only a fetch that started after that may read the new server value
    /// and drop the entry.
    private var pendingRSVP: [UUID: (status: RSVPStatus?, settledAfter: Int?)] = [:]
    private var pendingSave: [UUID: (saved: Bool, settledAfter: Int?)] = [:]
    private var fetchGeneration = 0

    private var lastBox: ExploreBox?
    private var lastRegion: MKCoordinateRegion? {
        didSet { rebuildMapItems() }
    }
    private var cache: [ExploreFetchKey: (fetchedAt: Date, events: [ExploreEvent])] = [:]
    private var suggestionCache: [ExploreSearchQuery: (fetchedAt: Date, events: [ExploreEvent])] = [:]
    private var locationSession: AnyObject?
    /// Read by tests.
    var cachedRegionCount: Int { cache.count }
    private var didResolveCity = false

    init(
        repository: any ExploreRepository = SupabaseExploreRepository.live,
        geocode: @escaping @Sendable (String) async -> CLLocationCoordinate2D? = { await ExploreGeocoder.coordinate(for: $0) },
        makeLocationSession: @escaping () -> AnyObject? = { CLServiceSession(authorization: .whenInUse) },
        debounce: Duration = .milliseconds(300),
        cacheLifetime: TimeInterval = 60,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        userLocation: (() -> CLLocationCoordinate2D?)? = nil,
        savedEvents: any SavedEventsClient = SupabaseSavedEventsClient(client: SupabaseClientProvider.shared),
        clusterEngine: any ClusterEngine = GridClusterEngine(),
        locationAccess: (() -> ExploreLocationAccess)? = nil
    ) {
        self.savedEvents = savedEvents
        self.repository = repository
        self.geocode = geocode
        self.makeLocationSession = makeLocationSession
        self.debounce = debounce
        self.cacheLifetime = cacheLifetime
        self.now = now
        self.calendar = calendar
        self.clusterEngine = clusterEngine
        // The defaults share one manager, so the point and the permission come from the same place.
        let manager = userLocation == nil || locationAccess == nil ? CLLocationManager() : nil
        self.userLocation = userLocation ?? { manager?.location?.coordinate }
        let readAccess = locationAccess ?? { manager.map { ExploreLocationAccess($0.authorizationStatus) } ?? .denied }
        readLocationAccess = readAccess
        self.locationAccess = readAccess()
    }

    // MARK: Lifecycle

    /// Holds the when-in-use location session, centres on the onboarding city once when the
    /// user hasn't moved the camera, and refetches the last box (a tab switch may have cancelled
    /// it; the cache answers within its lifetime). Failures leave the Edmonton default.
    func start() async {
        if locationSession == nil { locationSession = makeLocationSession() }
        refreshLocationAccess()
        if let lastBox { scheduleFetch(lastBox, debounce: false) }
        guard !didResolveCity else { return }
        do {
            guard let city = try await repository.myCity()?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !city.isEmpty,
                  let center = await geocode(city) else { return }
            didResolveCity = true
            guard !position.positionedByUser else { return }
            let region = MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: Self.cityLatitudeSpan, longitudeDelta: Self.cityLongitudeSpan)
            )
            position = .userLocation(fallback: .region(region))
        } catch {
            exploreLogger.error("Could not load the city for the map: \(error)")
        }
    }

    func stop() {
        refetchTask?.cancel()
        suggestTask?.cancel()
        isLoading = false
        locationSession = nil
    }

    // MARK: Actions

    func cameraDidChange(to region: MKCoordinateRegion) {
        lastRegion = region
        scheduleFetch(ExploreBox(region: region), debounce: true)
    }

    func retry() {
        guard let lastBox else { return }
        scheduleFetch(lastBox, debounce: false, bypassCache: true)
    }

    /// A card tap: selects the pin, drops the panel to middle and centres the map on the event.
    func selectFromList(_ id: UUID) {
        selectedEventID = id
        panelDetent = .middle
        centre(on: id)
    }

    /// A suggestion tap: pins the event into `events` when the area doesn't hold it, selects it, opens
    /// its detail at the middle height and flies the camera there. Injecting the full row means the
    /// pin and detail don't depend on the area fetch (capped, and it can fail).
    func selectSuggestion(_ id: UUID) {
        guard case .results(let rows) = suggestions, let event = rows.first(where: { $0.id == id }) else { return }
        // An area fetch for the old box must not land after this and clear the injected selection; the
        // camera move below schedules the fetch for the new box.
        refetchTask?.cancel()
        debouncePending = false
        isLoading = false
        stack = nil
        if !events.contains(where: { $0.id == id }) {
            pinnedEvent = event  // before selectedEventID: its didSet drops a pin that doesn't match
            events.append(event)
        }
        selectedEventID = id
        panelDetent = .middle
        let span = lastRegion?.span ?? Self.edmontonRegion.span
        position = .region(MKCoordinateRegion(
            center: event.coordinate,
            span: MKCoordinateSpan(
                latitudeDelta: min(span.latitudeDelta, Self.cityLatitudeSpan),
                longitudeDelta: min(span.longitudeDelta, Self.cityLongitudeSpan)
            )
        ))
    }

    /// The map's selection changed: a pin tap opens detail like a card tap; nil (empty map) closes
    /// detail and the venue list.
    func mapSelectionChanged(to id: UUID?) {
        if let id {
            // A pin outside the open venue list leaves it, so × doesn't return to an unrelated list.
            if stack?.eventIDs.contains(id) == false { stack = nil }
            selectFromList(id)
        } else {
            selectedEventID = nil
            stack = nil
        }
    }

    /// A cluster tap. A zoomable cluster flies the camera to fit its events; a stacked one (it can't
    /// separate any further) lists its events in the panel and leaves the camera alone.
    func selectCluster(_ id: String) {
        let cluster = mapItems.lazy.compactMap { item -> ExploreCluster? in
            if case .cluster(let cluster) = item, cluster.id == id { return cluster }
            return nil
        }.first
        guard let cluster else { return }
        if cluster.isStacked {
            stack = ExploreStack(eventIDs: cluster.events.map(\.id), title: cluster.title)
            selectedEventID = nil
            panelDetent = .middle
        } else {
            position = .rect(clusterEngine.zoomRect(for: cluster))
        }
    }

    /// The venue list's × button.
    func closeStack() {
        stack = nil
    }

    /// Re-reads the permission (the view calls it when the app becomes active). Gaining it drops the
    /// cached regions and refetches, so distances and Closest appear without a relaunch.
    func refreshLocationAccess() {
        let previous = locationAccess
        locationAccess = readLocationAccess()
        guard locationAccess == .allowed, previous != .allowed else { return }
        cache = [:]
        if let lastBox { scheduleFetch(lastBox, debounce: false, bypassCache: true) }
    }

    /// The × button.
    func closeDetail() {
        selectedEventID = nil
    }

    func showFriendsGoing(_ id: UUID) {
        friendsGoingEvent = events.first { $0.id == id }
    }

    private func centre(on id: UUID) {
        guard let event = events.first(where: { $0.id == id }) else { return }
        position = .region(MKCoordinateRegion(
            center: event.coordinate, span: lastRegion?.span ?? Self.edmontonRegion.span
        ))
    }

    // MARK: Optimistic writes

    func toggleGoing(_ id: UUID) { toggleRSVP(id, target: .going) }

    func toggleInterested(_ id: UUID) { toggleRSVP(id, target: .interested) }

    /// One status per event: choosing the other one replaces it, choosing the same one removes it.
    private func toggleRSVP(_ id: UUID, target: RSVPStatus) {
        guard !rsvpInFlight.contains(id), let event = events.first(where: { $0.id == id }) else { return }
        let previous = event.myStatus
        let updated: RSVPStatus? = previous == target ? nil : target
        rsvpInFlight.insert(id)
        pendingRSVP[id] = (updated, nil)
        patch(id) { $0.myStatus = updated }
        if updated == .going { goingHapticTrigger += 1 }
        writeTask = Task { [self, repository] in
            do {
                try await repository.setRSVP(eventID: id, status: updated)
                pendingRSVP[id] = (updated, fetchGeneration)
            } catch {
                patch(id) { $0.myStatus = previous }
                pendingRSVP[id] = nil
                toast = WBToastContent(message: "We couldn't update your plans. Please try again.", variant: .error)
                exploreLogger.error("Could not set the RSVP: \(error)")
            }
            rsvpInFlight.remove(id)
        }
    }

    func toggleSaved(_ id: UUID) {
        guard !saveInFlight.contains(id), let event = events.first(where: { $0.id == id }) else { return }
        let previous = event.isSaved
        saveInFlight.insert(id)
        pendingSave[id] = (!previous, nil)
        patch(id) { $0.isSaved = !previous }
        writeTask = Task { [self, savedEvents] in
            do {
                try await savedEvents.setSaved(eventID: id, saved: !previous)
                pendingSave[id] = (!previous, fetchGeneration)
            } catch {
                patch(id) { $0.isSaved = previous }
                pendingSave[id] = nil
                toast = WBToastContent(message: "We couldn't save this show. Please try again.", variant: .error)
                exploreLogger.error("Could not save the event: \(error)")
            }
            saveInFlight.remove(id)
        }
    }

    /// Edits the event in the list and in every cached region, so panning back keeps the change.
    private func patch(_ id: UUID, _ change: (inout ExploreEvent) -> Void) {
        if let index = events.firstIndex(where: { $0.id == id }) { change(&events[index]) }
        if pinnedEvent?.id == id { change(&pinnedEvent!) }
        if case .results(var rows) = suggestions, let index = rows.firstIndex(where: { $0.id == id }) {
            change(&rows[index])
            suggestions = .results(rows)
        }
        for key in Array(suggestionCache.keys) {
            guard var entry = suggestionCache[key], let index = entry.events.firstIndex(where: { $0.id == id }) else { continue }
            change(&entry.events[index])
            suggestionCache[key] = entry
        }
        for key in Array(cache.keys) {
            guard var entry = cache[key], let index = entry.events.firstIndex(where: { $0.id == id }) else { continue }
            change(&entry.events[index])
            cache[key] = entry
        }
    }

    /// Puts the values of unsettled writes on fetched rows.
    private func overlayingPendingWrites(_ rows: [ExploreEvent]) -> [ExploreEvent] {
        guard !pendingRSVP.isEmpty || !pendingSave.isEmpty else { return rows }
        return rows.map { row in
            var row = row
            if let pending = pendingRSVP[row.id] { row.myStatus = pending.status }
            if let pending = pendingSave[row.id] { row.isSaved = pending.saved }
            return row
        }
    }

    /// A fetch that started after a write finished has read the written value, so the overlay can go.
    private func dropPendingWrites(settledBefore generation: Int) {
        pendingRSVP = pendingRSVP.filter { entry in entry.value.settledAfter.map { $0 >= generation } ?? true }
        pendingSave = pendingSave.filter { entry in entry.value.settledAfter.map { $0 >= generation } ?? true }
    }

    func showMap() {
        panelDetent = .middle
    }

    func toggleCategory(_ category: EventCategory) {
        var updated = filters
        if updated.categories.contains(category) {
            updated.categories.remove(category)
        } else {
            updated.categories.insert(category)
        }
        update(filters: updated)
    }

    func clearCategories() {
        var updated = filters
        updated.categories = []
        update(filters: updated)
    }

    func setDates(_ range: ExploreDateRange?) {
        var updated = filters
        updated.dates = range
        update(filters: updated)
    }

    // MARK: Filter row helpers

    /// The clock the views read, so previews and tests can pin it (a show is "past" relative to this).
    var currentDate: Date { now() }

    var today: ExploreDay { ExploreDay(now(), calendar: calendar) }
    var todayRange: ExploreDateRange { .today(now: now(), calendar: calendar) }
    var weekendRange: ExploreDateRange? { .thisWeekend(now: now(), calendar: calendar) }

    var dateLabel: String {
        ExploreDateLabel.text(filters.dates, now: now(), calendar: calendar, locale: .current)
    }

    var dateAccessibilityValue: String {
        ExploreDateLabel.spoken(filters.dates, now: now(), calendar: calendar, locale: .current)
    }

    var typeLabel: String { filters.typeLabel }

    func setSort(_ sort: ExploreSort) {
        var updated = filters
        updated.sort = sort
        update(filters: updated)
    }

    /// Return: runs the pending debounced fetch now.
    func submitSearch() {
        if debouncePending, let lastBox { scheduleFetch(lastBox, debounce: false) }
    }

    func clearSearch() {
        searchText = ""
    }

    /// Typing refetches after the debounce; clearing refetches at once (usually from the cache).
    private func searchTextChanged() {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term != filters.text else { return }
        filters.text = term
        selectedEventID = nil
        stack = nil
        announceNextResult = true
        if let lastBox { scheduleFetch(lastBox, debounce: !term.isEmpty) }
        scheduleSuggestions(debounce: true)
    }

    /// A real change clears the selection and refetches the current box straight away.
    private func update(filters updated: ExploreFilters) {
        guard updated != filters else { return }
        filters = updated
        selectedEventID = nil
        stack = nil
        if let lastBox { scheduleFetch(lastBox, debounce: false) }
        scheduleSuggestions(debounce: false)
    }

    // MARK: Suggestions

    /// Its own task, so camera changes (which reschedule `refetchTask`) don't cancel it. Under the
    /// minimum length there is nothing to suggest.
    private func scheduleSuggestions(debounce shouldDebounce: Bool) {
        suggestTask?.cancel()
        guard filters.text.count >= ExploreSearchQuery.minimumLength else {
            suggestions = .hidden
            return
        }
        let wait = shouldDebounce ? debounce : .zero
        suggestTask = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let self else { return }
            await fetchSuggestions()
        }
    }

    private func fetchSuggestions() async {
        let userPoint = userLocation()
        let query = ExploreSearchQuery(
            text: filters.text, filters: filters, window: filters.dates?.window(calendar: calendar),
            near: userPoint ?? lastRegion?.center
        )
        if let entry = suggestionCache[query], now().timeIntervalSince(entry.fetchedAt) < cacheLifetime {
            applySuggestions(entry.events, term: query.text, hasUserOrigin: userPoint != nil)
            return
        }
        do {
            let rows = try await repository.search(query)
            guard !Task.isCancelled else { return }
            let current = now()
            suggestionCache = suggestionCache.filter { current.timeIntervalSince($0.value.fetchedAt) < cacheLifetime }
            suggestionCache[query] = (current, rows)
            applySuggestions(rows, term: query.text, hasUserOrigin: userPoint != nil)
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            suggestions = .hidden
            exploreLogger.error("Explore suggestions failed: \(error)")
        }
    }

    /// A distance from the map centre would read as "km away" in the detail, so only a real fix keeps it.
    private func applySuggestions(_ rows: [ExploreEvent], term: String, hasUserOrigin: Bool) {
        var rows = overlayingPendingWrites(rows)
        if !hasUserOrigin { rows = rows.map { var row = $0; row.distanceMeters = nil; return row } }
        suggestions = rows.isEmpty ? .noMatches(term) : .results(rows)
        suggestionsAnnouncementTrigger += 1
    }

    // MARK: Fetching

    private func scheduleFetch(_ box: ExploreBox, debounce shouldDebounce: Bool, bypassCache: Bool = false) {
        lastBox = box
        refetchTask?.cancel()
        let wait = shouldDebounce ? debounce : .zero
        debouncePending = wait > .zero
        refetchTask = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let self else { return }
            debouncePending = false
            await fetch(box, bypassCache: bypassCache)
        }
    }

    private func fetch(_ box: ExploreBox, bypassCache: Bool) async {
        let point = userLocation()
        hasUserLocation = point != nil
        // The label never claims an order the server didn't use.
        if filters.sort == .closest && point == nil { filters.sort = .soonest }
        let key = ExploreFetchKey(box: box, filters: filters)
        if !bypassCache, let entry = cache[key], now().timeIntervalSince(entry.fetchedAt) < cacheLifetime {
            apply(entry.events, text: key.filters.text, box: box)
            isLoading = false
            return
        }
        isLoading = true
        fetchGeneration += 1
        let generation = fetchGeneration
        do {
            var query = box.query
            query.categories = key.filters.categories
            let window = key.filters.dates?.window(calendar: calendar)
            query.from = window?.from
            query.to = window?.to
            query.sort = key.filters.sort
            query.text = key.filters.text
            query.userLatitude = point?.latitude
            query.userLongitude = point?.longitude
            let result = overlayingPendingWrites(try await repository.events(query))
            guard !Task.isCancelled else { return }
            let current = now()
            cache = cache.filter { current.timeIntervalSince($0.value.fetchedAt) < cacheLifetime }
            // After granting location the manager often has no fix yet; don't keep that point-less result.
            if point != nil || locationAccess != .allowed { cache[key] = (current, result) }
            apply(result, text: key.filters.text, box: box)
            dropPendingWrites(settledBefore: generation)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled {
                didFail = true
                announceNextResult = false
                exploreLogger.error("Explore fetch failed: \(error)")
            }
        }
        // Only the newest task clears the flag, so a cancelled one can't switch loading off.
        if !Task.isCancelled { isLoading = false }
    }

    /// `pinnedEvent` rides along while its place is inside the fetched box and the server doesn't
    /// return it. Panned out of the box it drops, and the selection with it. The cache never sees it.
    private func apply(_ fetched: [ExploreEvent], text: String, box: ExploreBox) {
        var result = fetched
        if let pinnedEvent {
            if fetched.contains(where: { $0.id == pinnedEvent.id }) {
                self.pinnedEvent = nil
            } else if box.contains(latitude: pinnedEvent.latitude, longitude: pinnedEvent.longitude) {
                result.append(pinnedEvent)
            }
        }
        events = result
        resultsText = text
        if announceNextResult {
            announceNextResult = false
            searchAnnouncementTrigger += 1
        }
        hasLoaded = true
        didFail = false
        if let selectedEventID, !result.contains(where: { $0.id == selectedEventID }) {
            self.selectedEventID = nil
        }
        if let stack {
            let remaining = stack.eventIDs.filter { id in result.contains { $0.id == id } }
            if remaining.isEmpty {
                self.stack = nil
            } else if remaining.count != stack.eventIDs.count {
                self.stack = ExploreStack(
                    eventIDs: remaining,
                    title: ExploreCluster.title(for: result.filter { remaining.contains($0.id) })
                )
            }
        }
    }
}
