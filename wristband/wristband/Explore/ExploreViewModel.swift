//
//  ExploreViewModel.swift
//  wristband
//
//  State for Explore (issues #154, #155): camera, selection, pins, the panel detent and filters,
//  and the debounced, cancellable, 60 s cached refetch of `explore_events` for the visible
//  region. A filter change refetches at once, so pins and cards change together. Search lives in
//  `SearchViewModel` and never touches the pins; the picks come back here: the quick chips set a filter, a
//  venue flies the camera, and a show flies there and opens (a pending show waits for the area fetch that
//  contains it). A show found by the full search (`explore_search`, any date and place) is pinned into
//  `events` until the area catches up. Picking an artist enters results: the pins swap to the artist's dates
//  (the same clustering, with labelled pins), the camera fits the dates already in view once the fetch lands, and
//  a capsule offers to zoom out to every date. Explore keeps fetching its own area underneath, so Cancel only
//  rebuilds the pins from `events`.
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

    /// The city and country at `point`, else the profile city and its country.
    static func home(near point: CLLocationCoordinate2D?, profileCity: String?) async -> HomePlace? {
        if let point, let request = MKReverseGeocodingRequest(location: CLLocation(latitude: point.latitude, longitude: point.longitude)),
           let address = try? await request.mapItems.first?.addressRepresentations {
            return HomePlace(city: address.cityName, countryCode: address.region?.identifier)
        }
        // A point that couldn't be named still anchors "close to you", so it mustn't be called the profile city.
        let city = point == nil ? profileCity : nil
        guard let profileCity else { return nil }
        // The picker stores only the name, so its own list decides which London this is.
        if let known = CityCatalog.all.first(where: { $0.name.caseInsensitiveCompare(profileCity) == .orderedSame }) {
            return HomePlace(city: city, countryCode: known.countryCode)
        }
        let item = try? await MKGeocodingRequest(addressString: profileCity)?.mapItems.first
        return HomePlace(city: city, countryCode: item?.addressRepresentations?.region?.identifier)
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

    var position: MapCameraPosition = .region(ExploreViewModel.edmontonRegion)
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
    /// A show picked from the full search that the area results don't hold yet. Merged into `events` by `apply`.
    private var pinnedEvent: ExploreEvent?
    /// A show picked from the typeahead: selected once a fetch whose box contains it applies.
    private var pendingShow: (id: UUID, latitude: Double, longitude: Double)?
    /// The shows the full search returned, by id, so tapping one can pin the whole event.
    private var fullSearchEvents: [UUID: ExploreEvent] = [:]

    /// The search bar's mode, query, focus and cards.
    let search: SearchViewModel

    /// Cancel: back to idle with the query cleared. The Explore pins are untouched.
    func cancelSearch() {
        pendingShow = nil
        if let pinnedID = pinnedEvent?.id, let event = fullSearchEvents[pinnedID] {
            fullSearchEvents = [pinnedID: event]
        } else {
            fullSearchEvents.removeAll()
        }
        search.cancel()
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
        if let results = search.artistResults {
            let pins = results.mappedShows.compactMap { $0.pinEvent(artist: results.artist) }
            if let lastRegion, mapWidth > 0 {
                mapItems = clusterEngine.items(for: pins, region: lastRegion, viewWidth: mapWidth, labelledPins: true)
            } else {
                mapItems = pins.map { .event($0) }
            }
            return
        }
        let source = visibleMapEvents
        let selected = selectedEvent
        let others = selected == nil ? source : source.filter { $0.id != selected?.id }
        var items: [ExploreMapItem]
        if let lastRegion, mapWidth > 0 {
            items = clusterEngine.items(for: others, region: lastRegion, viewWidth: mapWidth)
        } else {
            items = others.map { .event($0) }
        }
        if let selected { items.append(.event(selected)) }
        mapItems = items
    }

    private(set) var picks: ExplorePicks?
    private(set) var forYouOnly = true
    private var pickGeneration = 0

    func toggleForYouOnly() {
        setForYouOnly(!forYouOnly)
    }

    func setForYouOnly(_ enabled: Bool) {
        guard forYouOnly != enabled else { return }
        forYouOnly = enabled
        rebuildMapItems()
    }

    /// IDs of personalized picks that still match the current unstacked event list.
    private var activePickIDs: Set<UUID> {
        guard stack == nil, let picks, !picks.matches.isEmpty else { return [] }
        let eligible = Set(picks.request.eventIDs)
        return Set(picks.matches.map(\.id).filter { eligible.contains($0) })
    }

    var hasActivePicks: Bool { !activePickIDs.isEmpty }
    var isFilteringForYou: Bool { forYouOnly && hasActivePicks }

    private var visibleMapEvents: [ExploreEvent] {
        guard isFilteringForYou else { return events }
        let pickIDs = activePickIDs
        return events.filter { pickIDs.contains($0.id) }
    }

    func pickRequest(for viewer: UUID?) -> ExplorePickRequest? {
        guard !isLoading else { return nil }
        return ExplorePickRequest(viewer: viewer, events: events, now: currentDate, stacked: stack != nil)
    }

    func loadPicks(_ request: ExplorePickRequest?) async {
        pickGeneration += 1
        let generation = pickGeneration
        if picks?.request != request {
            picks = nil
            rebuildMapItems()
        }
        guard let request else { return }
        let matches = try? await repository.picks(for: request)
        guard !Task.isCancelled, generation == pickGeneration,
              request == pickRequest(for: request.viewer) else { return }
        picks = ExplorePicks(request: request, matches: matches ?? [])
        rebuildMapItems()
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
        if didFail && events.isEmpty && !isLoading { return "Couldn't load shows" }
        if !hasLoaded { return "Finding shows…" }
        if isFilteringForYou {
            let count = activePickIDs.count
            return count == 1 ? "1 pick for you" : "\(count) picks for you"
        }
        if events.count >= ExploreQuery.defaultLimit { return "\(ExploreQuery.defaultLimit)+ shows around here" }
        return events.count == 1 ? "1 show around here" : "\(events.count) shows around here"
    }

    let emptyTitle = "Nothing here yet"
    let emptyMessage = "Try another filter, or zoom out on the map."

    /// Read by tests to wait for a fetch to settle.
    private(set) var refetchTask: Task<Void, Never>?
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
    private let searchRepository: any SearchRepository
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
    private var locationSession: AnyObject?
    /// Read by tests.
    var cachedRegionCount: Int { cache.count }
    private var didResolveCity = false
    /// Set by the view from the Reduce Motion settings, for the camera fit that follows a load.
    var reducesMotion = false
    /// Loads the artist's dates, then fits the camera. Read by tests.
    private(set) var resultsTask: Task<Void, Never>?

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
        locationAccess: (() -> ExploreLocationAccess)? = nil,
        searchRepository: any SearchRepository = SupabaseSearchRepository.live,
        recentSearches: RecentSearchesStore? = nil,
        searchDebounce: Duration = .milliseconds(200)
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
        self.searchRepository = searchRepository
        // The defaults share one manager, so the point and the permission come from the same place.
        let manager = userLocation == nil || locationAccess == nil ? CLLocationManager() : nil
        let resolvedLocation = userLocation ?? { manager?.location?.coordinate }
        self.userLocation = resolvedLocation
        let readAccess = locationAccess ?? { manager.map { ExploreLocationAccess($0.authorizationStatus) } ?? .denied }
        readLocationAccess = readAccess
        let access = readAccess()
        self.locationAccess = access
        if access == .allowed { position = .userLocation(fallback: .region(Self.edmontonRegion)) }
        search = SearchViewModel(
            repository: searchRepository, recents: recentSearches, debounce: searchDebounce,
            nearPoint: { readAccess() == .allowed ? resolvedLocation() : nil }, now: now, calendar: calendar
        )
        search.extraShows = { [weak self] text in try await self?.fullSearchShows(text) }
        search.locateHome = {
            let city = try? await repository.myCity()?.trimmingCharacters(in: .whitespacesAndNewlines)
            return await ExploreGeocoder.home(
                near: readAccess() == .allowed ? resolvedLocation() : nil, profileCity: city.flatMap { $0.isEmpty ? nil : $0 }
            )
        }
        search.onResultsChange = { [weak self] in self?.resultsDidChange() }
    }

    private(set) var followedArtists: Set<String> = []
    private var followOwner: UUID?

    func refreshFollows(
        for viewer: UUID?,
        load: (UUID) async throws -> [String] = { id in
            try await SupabaseFavouriteArtistsStore(client: SupabaseClientProvider.shared).load(userID: id)
        }
    ) async {
        if viewer != followOwner {
            followedArtists = []
            followOwner = viewer
        }
        guard let viewer else { return }
        do {
            let names = try await load(viewer)
            guard !Task.isCancelled, viewer == followOwner else { return }
            followedArtists = Set(names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        } catch {
            // A transient failure keeps this viewer’s last successful preferences.
            if !Task.isCancelled { exploreLogger.error("Could not refresh followed artists for Explore") }
        }
    }

    enum VenueLocation {
        case checking, precise, cityOnly, unavailable
    }

    /// Explore rows omit source. setlist.fm supplies city coordinates even for announced shows.
    func venueLocation(for eventID: UUID) async -> VenueLocation {
        do {
            let show = try await searchRepository.event(id: eventID)
            return show.source == "setlistfm" ? .cityOnly : .precise
        } catch {
            return .unavailable
        }
    }

    // MARK: Lifecycle

    /// Holds the when-in-use location session, centres on the onboarding city once when the
    /// user hasn't moved the camera, and refetches the last box (a tab switch may have cancelled
    /// it; the cache answers within its lifetime). Failures leave the Edmonton default.
    func start() async {
        refreshLocationAccess()
        if locationAccess == .allowed { startLocationSession() }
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
            position = locationAccess == .allowed ? .userLocation(fallback: .region(region)) : .region(region)
        } catch {
            exploreLogger.error("Could not load the city for the map: \(error)")
        }
    }

    func stop() {
        refetchTask?.cancel()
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
        pendingShow = nil
        selectedEventID = id
        panelDetent = .middle
        centre(on: id)
    }

    /// A show from the full search: pins the event into `events` when the area doesn't hold it, selects it, opens
    /// its detail at the middle height and flies the camera there. Injecting the full row means the
    /// pin and detail don't depend on the area fetch (capped, and it can fail), or on the date filter.
    func selectFarShow(_ event: ExploreEvent) {
        pendingShow = nil
        // An area fetch for the old box must not land after this and clear the injected selection; the
        // camera move below schedules the fetch for the new box.
        refetchTask?.cancel()
        isLoading = false
        stack = nil
        if !events.contains(where: { $0.id == event.id }) {
            pinnedEvent = event  // before selectedEventID: its didSet drops a pin that doesn't match
            events.append(event)
        }
        selectedEventID = event.id
        panelDetent = .middle
        fly(to: event.coordinate)
    }

    /// Centres the camera, never wider than city zoom.
    private func fly(to coordinate: CLLocationCoordinate2D) {
        let span = lastRegion?.span ?? Self.edmontonRegion.span
        position = .region(MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(
                latitudeDelta: min(span.latitudeDelta, Self.cityLatitudeSpan),
                longitudeDelta: min(span.longitudeDelta, Self.cityLongitudeSpan)
            )
        ))
    }

    /// The map's selection changed: a pin tap opens detail like a card tap; nil (empty map) closes
    /// detail and the venue list.
    func mapSelectionChanged(to id: UUID?) {
        pendingShow = nil
        if let results = search.artistResults {
            if let id, let show = results.show(id: id) { results.open(show, log: false) }
            return
        }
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
        pendingShow = nil
        let cluster = mapItems.lazy.compactMap { item -> ExploreCluster? in
            if case .cluster(let cluster) = item, cluster.id == id { return cluster }
            return nil
        }.first
        guard let cluster else { return }
        if let results = search.artistResults {
            if cluster.isStacked {
                results.reveal(cluster.events.map(\.id))
                panelDetent = .middle
            } else {
                position = .rect(clusterEngine.zoomRect(for: cluster))
            }
        } else if cluster.isStacked {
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

    /// When onboarding was skipped, only an explicit tap can start a permission request.
    func requestLocation() {
        guard locationAccess == .notDetermined else { return }
        startLocationSession()
    }

    private func startLocationSession() {
        if locationSession == nil { locationSession = makeLocationSession() }
    }

    /// Re-reads the permission (the view calls it when the app becomes active). Gaining it drops the
    /// cached regions and refetches, so distances and Closest appear without a relaunch.
    func refreshLocationAccess() {
        let previous = locationAccess
        locationAccess = readLocationAccess()
        guard previous != locationAccess else { return }
        if locationAccess == .allowed {
            startLocationSession()
            if !position.positionedByUser, let region = position.region {
                position = .userLocation(fallback: .region(region))
            }
        } else {
            locationSession = nil
            if let fallback = position.fallbackPosition { position = fallback }
            cache = [:]
            return
        }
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

    // MARK: Artist results

    /// Entering or leaving results. Entering drops any selection, venue list and pending show, goes to the middle
    /// detent and loads the dates; the camera only moves once they land (`fitInitialResults`).
    private func resultsDidChange() {
        resultsTask?.cancel()
        resultsTask = nil
        if let results = search.artistResults {
            pendingShow = nil
            selectedEventID = nil
            stack = nil
            panelDetent = .middle
            results.onShowsChange = { [weak self] in self?.rebuildMapItems() }
            results.onToast = { [weak self] in self?.toast = $0 }
            results.onRetry = { [weak self, weak results] in
                if let results { self?.loadResults(results, retrying: true) }
            }
            loadResults(results)
        }
        rebuildMapItems()
    }

    /// Loads the dates, then fits the camera if the user hasn't moved it meanwhile.
    private func loadResults(_ results: ArtistResultsViewModel, retrying: Bool = false) {
        resultsTask?.cancel()
        let regionAtPick = lastRegion
        resultsTask = Task { [weak self, weak results] in
            guard let results else { return }
            if retrying { await results.retryLoad() } else { await results.load() }
            self?.fitInitialResults(results, regionAtPick: regionAtPick)
        }
    }

    /// Fits the dates already in view, unless the results are gone or failed, the user moved the camera while they
    /// loaded, or none is in view (then the camera stays and the capsule offers the rest).
    private func fitInitialResults(_ results: ArtistResultsViewModel, regionAtPick: MKCoordinateRegion?) {
        guard search.artistResults === results, results.loadState == .loaded, let lastRegion,
              Self.sameRegion(lastRegion, regionAtPick) else { return }
        let box = ExploreBox(region: lastRegion)
        let inView = results.mappedShows.compactMap(\.coordinate).filter { box.contains(latitude: $0.latitude, longitude: $0.longitude) }
        guard let rect = ArtistResultsGeometry.fitRect(for: inView) else { return }
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reducesMotion)) { position = .rect(rect) }
    }

    private static func sameRegion(_ first: MKCoordinateRegion, _ second: MKCoordinateRegion?) -> Bool {
        guard let second else { return false }
        return first.center.latitude == second.center.latitude && first.center.longitude == second.center.longitude
            && first.span.latitudeDelta == second.span.latitudeDelta && first.span.longitudeDelta == second.span.longitudeDelta
    }

    /// The filtered dates that have a place and lie outside the camera's settled region.
    var outsideAreaCount: Int {
        guard let results = search.artistResults, let lastRegion else { return 0 }
        return ArtistResultsGeometry.outsideCount(results.mappedShows.compactMap(\.coordinate), region: lastRegion)
    }

    /// "N more dates outside this area": results are loaded, some date is out of view, the panel isn't covering the
    /// map and no search card is up.
    var showsAreaCapsule: Bool {
        guard let results = search.artistResults, results.loadState == .loaded else { return false }
        return outsideAreaCount > 0 && panelDetent != .full && !search.showsCard
    }

    /// The capsule: fits every filtered date that has a place.
    func fitAllResultDates() {
        guard let results = search.artistResults,
              let rect = ArtistResultsGeometry.fitRect(for: results.mappedShows.compactMap(\.coordinate)) else { return }
        position = .rect(rect)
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
        if fullSearchEvents[id] != nil { change(&fullSearchEvents[id]!) }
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
        updated.freeOnly = false
        update(filters: updated)
    }

    func toggleFreeOnly() {
        var updated = filters
        updated.freeOnly.toggle()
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

    /// A real change clears the selection and refetches the current box straight away.
    private func update(filters updated: ExploreFilters) {
        guard updated != filters else { return }
        pendingShow = nil
        filters = updated
        selectedEventID = nil
        stack = nil
        if let lastBox { scheduleFetch(lastBox, debounce: false) }
    }

    // MARK: Search picks

    /// A quick chip: changes only its own filter dimension, then search returns to idle.
    func applyQuickFilter(_ chip: SearchQuickFilter) {
        var updated = filters
        switch chip {
        case .tonight: updated.dates = todayRange
        case .thisWeekend: if let weekend = weekendRange { updated.dates = weekend }
        case .festivals: updated.categories = [.festival]
        case .clubNights: updated.categories = [.club]
        case .free: updated.freeOnly = true
        }
        update(filters: updated)
        cancelSearch()
    }

    /// A typeahead or full-search row. An artist enters results; a show flies there and opens; a venue flies there.
    func pickSearchHit(_ hit: SearchHit) {
        switch hit.kind {
        case .artist:
            if let artist = hit.artistRef { search.pickArtist(artist) }
        case .show:
            if let event = hit.entityID.flatMap({ fullSearchEvents[$0] }) {
                selectFarShow(event)
                cancelSearch()
            } else if hit.coordinate != nil {
                cancelSearch()
                focusOnShow(hit)
            } else if let artist = hit.artistRef {
                // No place to fly to: open the artist, as the reference design does.
                search.pickArtist(artist)
            }
        case .venue:
            guard let coordinate = hit.coordinate else { return }
            cancelSearch()
            fly(to: coordinate)
        }
    }

    /// Opens a show the typeahead found, using only the area fetch: widens the dates to the show's own day when the
    /// filter doesn't already cover it, clears the types (a type filter could hide it), flies there, and selects it
    /// once a fetch whose box contains it applies. If that fetch doesn't hold it, a toast says so.
    private func focusOnShow(_ hit: SearchHit) {
        guard let coordinate = hit.coordinate else { return }
        let day = hit.startsAt.map { ExploreDay($0, calendar: calendar) }
            ?? hit.day.map { ExploreDay(year: $0.year, month: $0.month, day: $0.day) }
        guard let day else { return }
        var updated = filters
        if !(filters.dates?.contains(day) ?? !hit.isPast) { updated.dates = ExploreDateRange(day: day) }
        updated.categories = []
        updated.freeOnly = false
        if updated == filters, let id = hit.entityID, events.contains(where: { $0.id == id }) {
            selectFromList(id)
            return
        }
        let filtersChanged = updated != filters
        update(filters: updated)
        pendingShow = hit.entityID.map { ($0, coordinate.latitude, coordinate.longitude) }
        // Unchanged filters mean `update` fetched nothing; the show may already be inside the current box.
        if !filtersChanged, let lastBox { scheduleFetch(lastBox, debounce: false) }
        fly(to: coordinate)
    }

    /// The full search's extra rows: shows from anywhere, past or upcoming, by name. `search_suggest` only reaches
    /// shows near you and past ones you or your friends logged.
    func fullSearchShows(_ text: String) async throws -> [SearchHit]? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= ExploreSearchQuery.minimumLength else { return nil }
        let point = userLocation()
        let rows = try await repository.search(ExploreSearchQuery(
            text: text, filters: ExploreFilters(), window: nil, near: point ?? lastRegion?.center,
            limit: SearchConstants.expandedLimit
        ))
        return overlayingPendingWrites(rows).map { row in
            var row = row
            // A distance from the map centre would read as "km away" in the detail, so only a real fix keeps it.
            if point == nil { row.distanceMeters = nil }
            fullSearchEvents[row.id] = row
            return SearchHit(
                id: "show:\(row.id.uuidString.lowercased())", kind: .show, entityID: row.id, title: row.name,
                meta: row.suggestionSubtitle(now: now()), startsAt: row.startsAt, day: showDay(of: row.startsAt),
                isPast: row.isPast(now: now()), venueName: row.venueName, city: row.venueCity,
                latitude: row.latitude, longitude: row.longitude
            )
        }
    }

    private func showDay(of date: Date) -> ShowDay? {
        let day = ExploreDay(date, calendar: calendar)
        return ShowDay(isoDate: String(format: "%04d-%02d-%02d", day.year, day.month, day.day))
    }

    // MARK: Fetching

    private func scheduleFetch(_ box: ExploreBox, debounce shouldDebounce: Bool, bypassCache: Bool = false) {
        lastBox = box
        refetchTask?.cancel()
        let wait = shouldDebounce ? debounce : .zero
        refetchTask = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let self else { return }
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
            apply(entry.events, box: box)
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
            query.freeOnly = key.filters.freeOnly
            query.userLatitude = point?.latitude
            query.userLongitude = point?.longitude
            let result = overlayingPendingWrites(try await repository.events(query))
            guard !Task.isCancelled else { return }
            let current = now()
            cache = cache.filter { current.timeIntervalSince($0.value.fetchedAt) < cacheLifetime }
            // After granting location the manager often has no fix yet; don't keep that point-less result.
            if point != nil || locationAccess != .allowed { cache[key] = (current, result) }
            apply(result, box: box)
            dropPendingWrites(settledBefore: generation)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled {
                didFail = true
                exploreLogger.error("Explore fetch failed: \(error)")
            }
        }
        // Only the newest task clears the flag, so a cancelled one can't switch loading off.
        if !Task.isCancelled { isLoading = false }
    }

    /// `pinnedEvent` rides along while its place is inside the fetched box and the server doesn't
    /// return it. Panned out of the box it drops, and the selection with it. The cache never sees it.
    private func apply(_ fetched: [ExploreEvent], box: ExploreBox) {
        var result = fetched
        if let pinnedEvent {
            if fetched.contains(where: { $0.id == pinnedEvent.id }) {
                self.pinnedEvent = nil
            } else if box.contains(latitude: pinnedEvent.latitude, longitude: pinnedEvent.longitude) {
                result.append(pinnedEvent)
            }
        }
        events = result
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
        if let pending = pendingShow, box.contains(latitude: pending.latitude, longitude: pending.longitude) {
            pendingShow = nil
            if result.contains(where: { $0.id == pending.id }) {
                selectedEventID = pending.id
                panelDetent = .middle
            } else {
                toast = WBToastContent(message: "We couldn't find that show on the map.", variant: .error)
            }
        }
    }
}
