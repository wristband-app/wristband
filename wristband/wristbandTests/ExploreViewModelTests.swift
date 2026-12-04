//
//  ExploreViewModelTests.swift
//  wristbandTests
//
//  Map state for Explore (issue #154): debounced, cancellable, cached refetch; selection; status;
//  fallback centre. A stub repository with a gate stands in for the network.
//

import Testing
import CoreLocation
import Foundation
import MapKit
import SwiftUI
@testable import wristband

// MARK: - Stub

private struct StubFailure: Error {}

/// Serves queued results in call order (the last one repeats). `gateNextCalls` holds that many
/// upcoming calls until `releaseAll()`.
private final class StubExploreRepository: ExploreRepository, @unchecked Sendable {
    var results: [Result<[ExploreEvent], Error>]
    var city: Result<String?, Error> = .success(nil)
    private(set) var queries: [ExploreQuery] = []
    private var gatesToHold = 0
    private var held: [CheckedContinuation<Void, Never>] = []

    init(_ results: [Result<[ExploreEvent], Error>] = [.success([])]) { self.results = results }

    func gateNextCalls(_ count: Int) { gatesToHold = count }

    func releaseAll() {
        let waiting = held
        held = []
        waiting.forEach { $0.resume() }
    }

    func releaseFirst() {
        guard !held.isEmpty else { return }
        held.removeFirst().resume()
    }

    func events(_ query: ExploreQuery) async throws -> [ExploreEvent] {
        queries.append(query)
        let result = results[min(queries.count, results.count) - 1]
        if gatesToHold > 0 {
            gatesToHold -= 1
            await withCheckedContinuation { held.append($0) }
        }
        return try result.get()
    }

    var rsvpResult: Result<Void, Error> = .success(())
    private(set) var rsvpCalls: [(eventID: UUID, status: RSVPStatus?)] = []
    var gateRSVP = false
    private var heldRSVP: CheckedContinuation<Void, Never>?
    var friends: [PersonResult] = []

    func releaseRSVP() {
        heldRSVP?.resume()
        heldRSVP = nil
    }

    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {
        rsvpCalls.append((eventID, status))
        if gateRSVP { await withCheckedContinuation { heldRSVP = $0 } }
        try rsvpResult.get()
    }

    // Suggestions: queued results (the last repeats), recorded queries and held calls, like `events`.
    var searchResults: [Result<[ExploreEvent], Error>] = [.success([])]
    private(set) var searchQueries: [ExploreSearchQuery] = []
    private var searchGatesToHold = 0
    private var heldSearches: [CheckedContinuation<Void, Never>] = []

    func gateNextSearches(_ count: Int) { searchGatesToHold = count }

    func releaseSearches() {
        let waiting = heldSearches
        heldSearches = []
        waiting.forEach { $0.resume() }
    }

    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent] {
        searchQueries.append(query)
        let result = searchResults[min(searchQueries.count, searchResults.count) - 1]
        if searchGatesToHold > 0 {
            searchGatesToHold -= 1
            await withCheckedContinuation { heldSearches.append($0) }
        }
        return try result.get()
    }

    func friendsGoing(eventID: UUID) async throws -> [PersonResult] { friends }
    func myCity() async throws -> String? { try city.get() }
}

private final class StubSavedEvents: SavedEventsClient, @unchecked Sendable {
    var result: Result<Void, Error> = .success(())
    private(set) var calls: [(eventID: UUID, saved: Bool)] = []
    var gate = false
    private var held: CheckedContinuation<Void, Never>?

    func release() {
        held?.resume()
        held = nil
    }

    func isSaved(eventID: UUID) async throws -> Bool { false }

    func setSaved(eventID: UUID, saved: Bool) async throws {
        calls.append((eventID, saved))
        if gate { await withCheckedContinuation { held = $0 } }
        try result.get()
    }
}

private final class TestClock {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
}

// MARK: - Helpers

private var edmontonCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Edmonton") ?? .gmt
    return calendar
}

private func makeEvent(_ name: String) -> ExploreEvent {
    ExploreEvent(
        id: UUID(), name: name, category: .concert, venueName: "Venue",
        latitude: 53.5, longitude: -113.5, startsAt: Date(timeIntervalSince1970: 1_800_100_000)
    )
}

private func region(latitude: Double = 53.5, longitude: Double = -113.5) -> MKCoordinateRegion {
    MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
        span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
    )
}

/// Lets queued main-actor work run until `condition` holds.
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { await Task.yield() }
}

// MARK: - Suite

@MainActor
@Suite("ExploreViewModel")
struct ExploreViewModelTests {

    private func makeModel(
        _ repository: StubExploreRepository,
        clock: TestClock = TestClock(),
        geocode: @escaping @Sendable (String) async -> CLLocationCoordinate2D? = { _ in nil },
        makeLocationSession: @escaping () -> AnyObject? = { nil },
        userLocation: @escaping () -> CLLocationCoordinate2D? = { nil },
        savedEvents: any SavedEventsClient = StubSavedEvents(),
        // Denied by default: allowed with no fix is the one state whose results aren't cached.
        locationAccess: @escaping () -> ExploreLocationAccess = { .denied },
        debounce: Duration = .zero
    ) -> ExploreViewModel {
        ExploreViewModel(
            repository: repository, geocode: geocode, makeLocationSession: makeLocationSession,
            debounce: debounce, cacheLifetime: 60, now: { clock.date }, calendar: edmontonCalendar,
            userLocation: userLocation, savedEvents: savedEvents, locationAccess: locationAccess
        )
    }

    // MARK: Refetch

    @Test func cameraChangeFetchesOnceWithTheOutwardRoundedBox() async throws {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5004, longitude: -113.5004))
        await model.refetchTask?.value
        let query = try #require(repository.queries.first)
        #expect(repository.queries.count == 1)
        #expect(query.minLatitude == 53.45)
        #expect(query.maxLatitude == 53.56)
        #expect(query.minLongitude == -113.56)
        #expect(query.maxLongitude == -113.45)
        #expect(model.events.count == 1)
    }

    @Test func twoQuickCameraChangesFetchOnceWithTheSecondBox() async throws {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        let query = try #require(repository.queries.first)
        #expect(repository.queries.count == 1)
        #expect(query.minLatitude == 54.45)
    }

    @Test func aCancelledInFlightFetchNeverApplies() async {
        let first = makeEvent("A")
        let second = makeEvent("B")
        let repository = StubExploreRepository([.success([first]), .success([second])])
        repository.gateNextCalls(1)
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await waitUntil { repository.queries.count == 1 }
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        repository.releaseAll()
        for _ in 0..<20 { await Task.yield() }
        #expect(model.events == [second])
        #expect(!model.isLoading)
    }

    @Test func keepsPinsWhileALaterFetchIsLoading() async {
        let first = makeEvent("A")
        let second = makeEvent("B")
        let repository = StubExploreRepository([.success([first]), .success([second])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        repository.gateNextCalls(1)
        model.cameraDidChange(to: region(latitude: 54.5))
        await waitUntil { repository.queries.count == 2 }
        #expect(model.events == [first])
        #expect(model.isLoading)
        #expect(model.status == .none)
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.events == [second])
        #expect(!model.isLoading)
    }

    @Test func aFailureKeepsPinsAndRetryRefetchesTheLastBox() async throws {
        let first = makeEvent("A")
        let repository = StubExploreRepository([.success([first]), .failure(StubFailure()), .success([first])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.events == [first])
        #expect(model.status == .failed)

        model.retry()
        await model.refetchTask?.value
        #expect(repository.queries.count == 3)
        #expect(repository.queries[2] == repository.queries[1])
        #expect(model.status == .none)
    }

    // MARK: Cache

    @Test func cacheServesWithinSixtySecondsAndExpiresAfter() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let clock = TestClock()
        let model = makeModel(repository, clock: clock)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        clock.date.addTimeInterval(30)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(repository.queries.count == 1)

        clock.date.addTimeInterval(31)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
    }

    @Test func aCancelledFetchThatFailsNeverMarksFailureOrClearsLoading() async {
        let repository = StubExploreRepository([.failure(StubFailure()), .success([makeEvent("B")])])
        repository.gateNextCalls(2)
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await waitUntil { repository.queries.count == 1 }
        model.cameraDidChange(to: region(latitude: 54.5))
        await waitUntil { repository.queries.count == 2 }
        // The stale first request finishes with an error while the second is still in flight.
        repository.releaseFirst()
        for _ in 0..<20 { await Task.yield() }
        #expect(!model.didFail)
        #expect(model.isLoading)
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.events.count == 1)
        #expect(!model.isLoading)
        #expect(model.status == .none)
    }

    @Test func aCancelledFetchThatSucceedsLateDoesNotOverwriteOrStopLoading() async {
        let stale = makeEvent("A")
        let fresh = makeEvent("B")
        let repository = StubExploreRepository([.success([stale]), .success([fresh])])
        repository.gateNextCalls(2)
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await waitUntil { repository.queries.count == 1 }
        model.cameraDidChange(to: region(latitude: 54.5))
        await waitUntil { repository.queries.count == 2 }
        repository.releaseFirst()
        for _ in 0..<20 { await Task.yield() }
        #expect(model.events.isEmpty)
        #expect(!model.hasLoaded)
        #expect(model.isLoading)
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.events == [fresh])
        // A's box must not have been cached with B's or A's result.
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        #expect(repository.queries.count == 3)
    }

    // MARK: Selection

    @Test func selectionSetsClearsAndPutsTheSelectedPinLast() async throws {
        let first = makeEvent("A")
        let second = makeEvent("B")
        let repository = StubExploreRepository([.success([first, second])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value

        model.selectedEventID = first.id
        #expect(model.selectedEventID == first.id)
        #expect(model.mapItems.last == .event(first))
        model.selectedEventID = nil
        #expect(model.selectedEventID == nil)
        #expect(model.mapItems == [.event(first), .event(second)])
    }

    @Test func aRefetchWithoutTheSelectedEventClearsItAndOneWithItKeepsIt() async {
        let kept = makeEvent("A")
        let dropped = makeEvent("B")
        let repository = StubExploreRepository([.success([kept, dropped]), .success([kept]), .success([kept])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        model.selectedEventID = kept.id
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.selectedEventID == kept.id)

        model.selectedEventID = dropped.id
        model.cameraDidChange(to: region(latitude: 55.5))
        await model.refetchTask?.value
        #expect(model.selectedEventID == nil)
    }

    @Test func expiredEntriesAreDroppedWhenAnotherRegionIsCached() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let clock = TestClock()
        let model = makeModel(repository, clock: clock)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        clock.date.addTimeInterval(61)
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(model.cachedRegionCount == 1)
    }

    // MARK: Status

    @Test func statusFollowsTheFetch() async {
        let repository = StubExploreRepository([.success([]), .success([makeEvent("A")]), .failure(StubFailure())])
        repository.gateNextCalls(1)
        let model = makeModel(repository)
        #expect(model.status == .none)
        model.cameraDidChange(to: region(latitude: 53.5))
        await waitUntil { repository.queries.count == 1 }
        #expect(model.status == .loading)
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.status == .empty)

        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.status == .none)

        model.cameraDidChange(to: region(latitude: 55.5))
        await model.refetchTask?.value
        #expect(model.status == .failed)
    }

    // MARK: Fallback centre

    private func centre(of model: ExploreViewModel) -> CLLocationCoordinate2D? {
        model.position.fallbackPosition?.region?.center
    }

    @Test func aGeocodedCityBecomesTheFallbackCentre() async throws {
        let repository = StubExploreRepository()
        repository.city = .success("Calgary")
        let model = makeModel(repository, geocode: { _ in CLLocationCoordinate2D(latitude: 51.05, longitude: -114.07) })
        await model.start()
        let point = try #require(centre(of: model))
        #expect(abs(point.latitude - 51.05) < 0.0001)
        #expect(abs(point.longitude + 114.07) < 0.0001)
    }

    @Test(arguments: ["nil city", "blank city", "geocode failure", "city read failure"])
    func otherwiseTheFallbackCentreStaysEdmonton(_ scenario: String) async throws {
        let repository = StubExploreRepository()
        switch scenario {
        case "nil city": repository.city = .success(nil)
        case "blank city": repository.city = .success("  ")
        case "city read failure": repository.city = .failure(StubFailure())
        default: repository.city = .success("Atlantis")
        }
        let model = makeModel(repository, geocode: { _ in nil })
        await model.start()
        let point = try #require(centre(of: model))
        #expect(point.latitude == ExploreViewModel.edmontonCenter.latitude)
        #expect(point.longitude == ExploreViewModel.edmontonCenter.longitude)
    }

    // MARK: Lifecycle

    @Test func startCreatesOneLocationSessionAndStopCancelsTheFetch() async {
        let repository = StubExploreRepository()
        repository.gateNextCalls(1)
        var sessionCount = 0
        let model = makeModel(repository, makeLocationSession: {
            sessionCount += 1
            return NSObject()
        })
        await model.start()
        await model.start()
        #expect(sessionCount == 1)

        model.cameraDidChange(to: region())
        await waitUntil { repository.queries.count == 1 }
        let task = model.refetchTask
        model.stop()
        #expect(task?.isCancelled == true)
        #expect(!model.isLoading)
        repository.releaseAll()
    }

    @Test func startAfterATabSwitchCancelledTheFirstFetchRefetchesTheLastBox() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        repository.gateNextCalls(1)
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await waitUntil { repository.queries.count == 1 }
        model.stop()
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.events.isEmpty)

        await model.start()
        await model.refetchTask?.value
        #expect(model.events.count == 1)
        #expect(model.status == .none)
    }

    // MARK: Filters

    /// A model that has fetched once, so filter changes have a box to refetch.
    private func loadedModel(
        _ repository: StubExploreRepository, clock: TestClock = TestClock(),
        userLocation: @escaping () -> CLLocationCoordinate2D? = { nil }
    ) async -> ExploreViewModel {
        let model = makeModel(repository, clock: clock, userLocation: userLocation)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        return model
    }

    @Test func toggleCategoryRefetchesAtOnceWithTheCategoryAndClearsTheSelection() async throws {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        model.selectedEventID = event.id
        model.toggleCategory(.club)
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(repository.queries[1].categories == [.club])
        #expect(model.selectedEventID == nil)
    }

    @Test func todaySendsLocalMidnightToTheNextMidnight() async throws {
        let clock = TestClock()
        let repository = StubExploreRepository()
        let model = await loadedModel(repository, clock: clock)
        model.setDates(model.todayRange)
        await model.refetchTask?.value
        let query = try #require(repository.queries.last)
        let midnight = edmontonCalendar.startOfDay(for: clock.date)
        #expect(query.from == midnight)
        #expect(query.to == edmontonCalendar.date(byAdding: .day, value: 1, to: midnight))
    }

    @Test func aRangeEndsAtTheMidnightAfterItsLastDay() async throws {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        let first = ExploreDay(year: 2026, month: 12, day: 10)
        model.setDates(ExploreDateRange(first, ExploreDay(year: 2026, month: 12, day: 12)))
        await model.refetchTask?.value
        let query = try #require(repository.queries.last)
        #expect(query.from == first.start(in: edmontonCalendar))
        #expect(query.to == ExploreDay(year: 2026, month: 12, day: 13).start(in: edmontonCalendar))
    }

    @Test func anyDateSendsNoRangeAndANarrowerRangeSendsOne() async throws {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        let first = try #require(repository.queries.first)
        #expect(first.from == nil)
        #expect(first.to == nil)
        model.setDates(model.todayRange)
        await model.refetchTask?.value
        #expect(repository.queries.last?.from != nil)
        #expect(repository.queries.last?.to != nil)
        // Back to Any date: the first key is still cached, so nothing is fetched again.
        model.setDates(nil)
        await model.refetchTask?.value
        #expect(model.filters.dates == nil)
        #expect(repository.queries.count == 2)
    }

    @Test func searchTextDatesAndTypesLandInOneQuery() async throws {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        model.setDates(model.todayRange)
        model.toggleCategory(.concert)
        model.searchText = "night"
        await model.refetchTask?.value
        let query = try #require(repository.queries.last)
        #expect(query.text == "night")
        #expect(query.categories == [.concert])
        #expect(query.from == edmontonCalendar.startOfDay(for: TestClock().date))
    }

    @Test func labelsFollowTheFilters() async {
        let model = await loadedModel(StubExploreRepository())
        #expect(model.dateLabel == "Any date")
        #expect(model.typeLabel == "All")
        model.setDates(model.todayRange)
        model.toggleCategory(.club)
        model.toggleCategory(.concert)
        #expect(model.dateLabel == "Today")
        #expect(model.dateAccessibilityValue == "Today")
        #expect(model.typeLabel == "Concerts, Club nights")
    }

    @Test func clearCategoriesWithNoneSelectedDoesNotFetch() async {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        model.clearCategories()
        await model.refetchTask?.value
        #expect(repository.queries.count == 1)
    }

    @Test func setSortSendsTheSort() async throws {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        model.setSort(.friends)
        await model.refetchTask?.value
        #expect(repository.queries.last?.sort == .friends)
    }

    @Test func filtersAreInTheCacheKey() async {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        model.toggleCategory(.club)
        await model.refetchTask?.value
        model.toggleCategory(.club)
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        model.toggleCategory(.club)
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
    }

    @Test func aLocationIsSentAndRemembered() async throws {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository, userLocation: { CLLocationCoordinate2D(latitude: 53.5, longitude: -113.5) })
        let query = try #require(repository.queries.first)
        #expect(query.userLatitude == 53.5)
        #expect(query.userLongitude == -113.5)
        #expect(model.hasUserLocation)
    }

    @Test func closestFallsBackToSoonestWithoutALocation() async throws {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        model.setSort(.closest)
        await model.refetchTask?.value
        #expect(repository.queries.last?.sort == .soonest)
        #expect(model.filters.sort == .soonest)
        #expect(!model.hasUserLocation)
    }

    @Test func dateAndSortChangesClearTheSelectionAndRepeatsDoNot() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository, userLocation: { CLLocationCoordinate2D(latitude: 53.5, longitude: -113.5) })
        model.selectedEventID = event.id
        model.setDates(nil)
        #expect(model.selectedEventID == event.id)
        #expect(repository.queries.count == 1)
        model.setDates(model.todayRange)
        await model.refetchTask?.value
        #expect(model.selectedEventID == nil)
        model.selectedEventID = event.id
        model.setSort(.friends)
        await model.refetchTask?.value
        #expect(model.selectedEventID == nil)
        #expect(repository.queries.count == 3)
        model.selectedEventID = event.id
        model.setSort(.friends)
        #expect(model.selectedEventID == event.id)
    }

    @Test func categoriesAreMultiSelectAndClearCategoriesEmptiesThem() async {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        model.toggleCategory(.concert)
        await model.refetchTask?.value
        model.toggleCategory(.club)
        await model.refetchTask?.value
        #expect(repository.queries.last?.categories == [.concert, .club])
        model.clearCategories()
        await model.refetchTask?.value
        #expect(model.filters.categories.isEmpty)
        // Back to the first key, so the 60 s cache answers and nothing is fetched again.
        #expect(repository.queries.count == 3)
    }

    @Test func aFilterChangeBeforeAnyCameraReportDoesNotFetch() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.toggleCategory(.club)
        await model.refetchTask?.value
        #expect(repository.queries.isEmpty)
        #expect(model.filters.categories == [.club])
    }

    @Test func closestStaysClosestWithALocation() async {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository, userLocation: { CLLocationCoordinate2D(latitude: 53.5, longitude: -113.5) })
        model.setSort(.closest)
        await model.refetchTask?.value
        #expect(repository.queries.last?.sort == .closest)
        #expect(model.filters.sort == .closest)
    }

    @Test func aDateChangeIsAFreshCacheKey() async {
        let repository = StubExploreRepository()
        let model = await loadedModel(repository)
        let today = model.todayRange
        model.setDates(today)
        await model.refetchTask?.value
        model.setDates(nil)
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        model.setDates(today)
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        model.setDates(ExploreDateRange(day: model.today.adding(days: 3, calendar: edmontonCalendar) ?? model.today))
        await model.refetchTask?.value
        #expect(repository.queries.count == 3)
    }

    // MARK: Panel

    @Test func countTextFollowsTheState() async {
        let repository = StubExploreRepository([.success([makeEvent("A")]), .success([makeEvent("A"), makeEvent("B")])])
        let model = makeModel(repository)
        #expect(model.countText == "Finding events…")
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(model.countText == "1 event in this area")
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.countText == "2 events in this area")
    }

    @Test func countTextWhenFailedAndAtTheLimit() async {
        let failing = makeModel(StubExploreRepository([.failure(StubFailure())]))
        failing.cameraDidChange(to: region())
        await failing.refetchTask?.value
        #expect(failing.countText == "Couldn't load events")

        let many = (0..<ExploreQuery.defaultLimit).map { makeEvent("E\($0)") }
        let full = makeModel(StubExploreRepository([.success(many)]))
        full.cameraDidChange(to: region())
        await full.refetchTask?.value
        #expect(full.countText == "100+ events in this area")
    }

    @Test func selectFromListSelectsDropsToMiddleAndCentresTheMap() async throws {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        model.panelDetent = .full
        model.selectFromList(event.id)
        #expect(model.selectedEventID == event.id)
        #expect(model.panelDetent == .middle)
        let centre = try #require(model.position.region?.center)
        #expect(centre.latitude == event.latitude)
        #expect(centre.longitude == event.longitude)
    }

    @Test func mapButtonShowsOnlyAtFullWithNothingSelected() {
        let model = makeModel(StubExploreRepository())
        #expect(model.panelDetent == .middle)
        #expect(!model.showsMapButton)
        model.panelDetent = .full
        #expect(model.showsMapButton)
        model.selectedEventID = UUID()
        #expect(!model.showsMapButton)
        model.selectedEventID = nil
        model.showMap()
        #expect(model.panelDetent == .middle)
    }

    @Test func isRefreshingWhileLoadingWithEventsOnScreen() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = await loadedModel(repository)
        #expect(!model.isRefreshing)
        repository.gateNextCalls(1)
        model.toggleCategory(.club)
        await waitUntil { repository.queries.count == 2 }
        #expect(model.isRefreshing)
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(!model.isRefreshing)
    }

    // MARK: Detail

    @Test func mapSelectionChangedSelectsDropsToMiddleAndCentres() async throws {
        let event = makeEvent("A")
        let model = await loadedModel(StubExploreRepository([.success([event])]))
        model.panelDetent = .peek
        model.mapSelectionChanged(to: event.id)
        #expect(model.selectedEventID == event.id)
        #expect(model.selectedEvent == event)
        #expect(model.panelDetent == .middle)
        let centre = try #require(model.position.region?.center)
        #expect(centre.latitude == event.latitude)
    }

    @Test func mapSelectionNilClearsTheSelection() async {
        let event = makeEvent("A")
        let model = await loadedModel(StubExploreRepository([.success([event])]))
        model.mapSelectionChanged(to: event.id)
        model.mapSelectionChanged(to: nil)
        #expect(model.selectedEventID == nil)
        #expect(model.selectedEvent == nil)
    }

    @Test func closeDetailClearsTheSelection() async {
        let event = makeEvent("A")
        let model = await loadedModel(StubExploreRepository([.success([event])]))
        model.selectFromList(event.id)
        model.closeDetail()
        #expect(model.selectedEventID == nil)
    }

    @Test func showFriendsGoingSetsThePushTarget() async {
        let event = makeEvent("A")
        let model = await loadedModel(StubExploreRepository([.success([event])]))
        model.showFriendsGoing(event.id)
        #expect(model.friendsGoingEvent == event)
    }

    // MARK: Optimistic writes

    @Test func toggleGoingIsOptimisticAndCallsSetRSVPGoing() async throws {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        repository.gateRSVP = true
        model.toggleGoing(event.id)
        #expect(model.events.first?.myStatus == .going)
        await waitUntil { !repository.rsvpCalls.isEmpty }
        repository.releaseRSVP()
        await model.writeTask?.value
        let call = try #require(repository.rsvpCalls.first)
        #expect(call.eventID == event.id)
        #expect(call.status == .going)
        #expect(model.events.first?.myStatus == .going)
        #expect(model.toast == nil)
    }

    @Test func toggleGoingOffSendsNil() async throws {
        var event = makeEvent("A")
        event.myStatus = .going
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        model.toggleGoing(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == nil)
        let call = try #require(repository.rsvpCalls.first)
        #expect(call.status == nil)
    }

    @Test func goingOnBumpsTheHapticTriggerAndOffDoesNot() async {
        let event = makeEvent("A")
        let model = await loadedModel(StubExploreRepository([.success([event])]))
        model.toggleGoing(event.id)
        await model.writeTask?.value
        #expect(model.goingHapticTrigger == 1)
        model.toggleGoing(event.id)
        await model.writeTask?.value
        #expect(model.goingHapticTrigger == 1)
    }

    @Test func aFailedGoingWriteRollsBackAndShowsAToast() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        repository.rsvpResult = .failure(StubFailure())
        let model = await loadedModel(repository)
        model.toggleGoing(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == nil)
        #expect(model.toast?.variant == .error)
        #expect(model.toast?.message == "We couldn't update your plans. Please try again.")
    }

    @Test func aFailedInterestedWriteRollsBackAndShowsAToast() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        repository.rsvpResult = .failure(StubFailure())
        let model = await loadedModel(repository)
        model.toggleInterested(event.id)
        #expect(model.events.first?.myStatus == .interested)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == nil)
        #expect(model.toast?.variant == .error)
    }

    @Test func aFailedSaveRollsBackAndShowsAToast() async {
        let event = makeEvent("A")
        let saved = StubSavedEvents()
        saved.result = .failure(StubFailure())
        let model = makeModel(StubExploreRepository([.success([event])]), savedEvents: saved)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.toggleSaved(event.id)
        #expect(model.events.first?.isSaved == true)
        await model.writeTask?.value
        #expect(model.events.first?.isSaved == false)
        #expect(model.toast?.message == "We couldn't save this show. Please try again.")
    }

    @Test func toggleSavedFlipsAndCallsTheClient() async throws {
        let event = makeEvent("A")
        let saved = StubSavedEvents()
        let model = makeModel(StubExploreRepository([.success([event])]), savedEvents: saved)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.toggleSaved(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.isSaved == true)
        let call = try #require(saved.calls.first)
        #expect(call.saved)
        #expect(model.toast == nil)
    }

    @Test func interestedWhileGoingSwitchesToInterested() async throws {
        var event = makeEvent("A")
        event.myStatus = .going
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        model.toggleInterested(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == .interested)
        let call = try #require(repository.rsvpCalls.first)
        #expect(call.status == .interested)
    }

    @Test func aSecondTapWhileInFlightIsIgnored() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        repository.gateRSVP = true
        model.toggleGoing(event.id)
        model.toggleGoing(event.id)
        model.toggleInterested(event.id)
        await waitUntil { !repository.rsvpCalls.isEmpty }
        repository.releaseRSVP()
        await model.writeTask?.value
        #expect(repository.rsvpCalls.count == 1)
        #expect(model.events.first?.myStatus == .going)
    }

    @Test func aSuccessfulToggleIsKeptOnACacheHit() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event]), .success([makeEvent("B")])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        model.toggleGoing(event.id)
        await model.writeTask?.value
        model.cameraDidChange(to: region(latitude: 60))
        await model.refetchTask?.value
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(model.events.first?.myStatus == .going)
    }

    @Test func aRollbackAlsoRestoresTheCachedEvent() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event]), .success([makeEvent("B")])])
        repository.rsvpResult = .failure(StubFailure())
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        model.toggleGoing(event.id)
        await model.writeTask?.value
        model.cameraDidChange(to: region(latitude: 60))
        await model.refetchTask?.value
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        #expect(model.events.first?.myStatus == nil)
    }

    @Test func aRefetchDuringAWriteKeepsTheOptimisticValue() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event]), .success([event])])
        let model = await loadedModel(repository)
        repository.gateRSVP = true
        model.toggleGoing(event.id)
        await waitUntil { !repository.rsvpCalls.isEmpty }
        model.retry()
        await model.refetchTask?.value
        #expect(model.events.first?.myStatus == .going)
        repository.releaseRSVP()
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == .going)
    }

    @Test func aFetchStartedBeforeTheWriteFinishedCannotUndoIt() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event]), .success([event]), .success([event])])
        let model = await loadedModel(repository)
        repository.gateNextCalls(1)
        model.retry()
        await waitUntil { repository.queries.count == 2 }
        model.toggleGoing(event.id)
        await model.writeTask?.value
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.events.first?.myStatus == .going)
        model.retry()
        await model.refetchTask?.value
        #expect(model.events.first?.myStatus == .going)
    }

    // MARK: Optimistic writes (QA additions)

    @Test func goingWhileInterestedSwitchesToGoing() async throws {
        var event = makeEvent("A")
        event.myStatus = .interested
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        model.toggleGoing(event.id)
        #expect(model.events.first?.myStatus == .going)
        await model.writeTask?.value
        let call = try #require(repository.rsvpCalls.first)
        #expect(call.status == .going)
        #expect(repository.rsvpCalls.count == 1)
        #expect(model.goingHapticTrigger == 1)
    }

    @Test func interestedTappedAgainSendsNil() async throws {
        var event = makeEvent("A")
        event.myStatus = .interested
        let repository = StubExploreRepository([.success([event])])
        let model = await loadedModel(repository)
        model.toggleInterested(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == nil)
        let call = try #require(repository.rsvpCalls.first)
        #expect(call.status == nil)
    }

    @Test func aFailedSwitchRestoresThePreviousStatusAndAllowsARetap() async throws {
        var event = makeEvent("A")
        event.myStatus = .going
        let repository = StubExploreRepository([.success([event])])
        repository.rsvpResult = .failure(StubFailure())
        let model = await loadedModel(repository)
        model.toggleInterested(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == .going)
        #expect(model.toast?.variant == .error)
        repository.rsvpResult = .success(())
        model.toggleInterested(event.id)
        await model.writeTask?.value
        #expect(repository.rsvpCalls.count == 2)
        #expect(model.events.first?.myStatus == .interested)
    }

    @Test func aSecondSaveTapWhileInFlightIsIgnored() async {
        let event = makeEvent("A")
        let saved = StubSavedEvents()
        saved.gate = true
        let model = makeModel(StubExploreRepository([.success([event])]), savedEvents: saved)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.toggleSaved(event.id)
        model.toggleSaved(event.id)
        await waitUntil { !saved.calls.isEmpty }
        saved.release()
        await model.writeTask?.value
        #expect(saved.calls.count == 1)
        #expect(model.events.first?.isSaved == true)
    }

    @Test func aRefetchDuringASaveKeepsTheOptimisticValue() async {
        let event = makeEvent("A")
        let saved = StubSavedEvents()
        saved.gate = true
        let model = makeModel(StubExploreRepository([.success([event]), .success([event])]), savedEvents: saved)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.toggleSaved(event.id)
        await waitUntil { !saved.calls.isEmpty }
        model.retry()
        await model.refetchTask?.value
        #expect(model.events.first?.isSaved == true)
        saved.release()
        await model.writeTask?.value
        #expect(model.events.first?.isSaved == true)
    }

    @Test func aFailedWriteAfterAMidWriteRefetchRollsBackEventsAndCache() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event]), .success([event]), .success([makeEvent("B")])])
        repository.rsvpResult = .failure(StubFailure())
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        repository.gateRSVP = true
        model.toggleGoing(event.id)
        await waitUntil { !repository.rsvpCalls.isEmpty }
        model.retry()
        await model.refetchTask?.value
        #expect(model.events.first?.myStatus == .going)
        repository.releaseRSVP()
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == nil)
        // Away and back: the cache entry written by the mid-write refetch must not keep the failed value.
        model.cameraDidChange(to: region(latitude: 60))
        await model.refetchTask?.value
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        #expect(model.events.first?.myStatus == nil)
    }

    @Test func goingAndSavingTheSameEventAreIndependentInFlightWrites() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let saved = StubSavedEvents()
        let model = makeModel(repository, savedEvents: saved)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.toggleGoing(event.id)
        model.toggleSaved(event.id)
        await model.writeTask?.value
        #expect(model.events.first?.myStatus == .going)
        #expect(model.events.first?.isSaved == true)
    }

    // MARK: Clusters and the venue list

    private func placed(_ name: String, venue: String, latitude: Double, longitude: Double, minutes: Int = 0) -> ExploreEvent {
        ExploreEvent(
            id: UUID(), name: name, category: .concert, venueName: venue, latitude: latitude, longitude: longitude,
            startsAt: Date(timeIntervalSince1970: 1_800_100_000 + Double(minutes) * 60)
        )
    }

    /// Two events at one venue (stacked), two 300 m apart (zoomable) and one alone, all in the Edmonton city view.
    private func clusterFixtures() -> (stacked: [ExploreEvent], zoomable: [ExploreEvent], lone: ExploreEvent) {
        let stacked = [
            placed("Night Fever", venue: "Rogers Place", latitude: 53.5469, longitude: -113.4979, minutes: 0),
            placed("Oilers vs Flames", venue: "Rogers Place", latitude: 53.5469, longitude: -113.4979, minutes: 60),
        ]
        let zoomable = [
            placed("Early", venue: "North Hall", latitude: 53.60, longitude: -113.40),
            placed("Late", venue: "North Barn", latitude: 53.6027, longitude: -113.40),
        ]
        return (stacked, zoomable, placed("Lone", venue: "Far Away", latitude: 53.49, longitude: -113.58))
    }

    private func clusteredModel(
        selecting selected: UUID? = nil, locationAccess: @escaping () -> ExploreLocationAccess = { .allowed }
    ) async -> (model: ExploreViewModel, repository: StubExploreRepository, fixtures: (stacked: [ExploreEvent], zoomable: [ExploreEvent], lone: ExploreEvent)) {
        let fixtures = clusterFixtures()
        let repository = StubExploreRepository([.success(fixtures.stacked + fixtures.zoomable + [fixtures.lone])])
        let model = makeModel(repository, locationAccess: locationAccess)
        model.mapWidth = 393
        model.cameraDidChange(to: ExploreViewModel.edmontonRegion)
        await model.refetchTask?.value
        model.selectedEventID = selected
        return (model, repository, fixtures)
    }

    private func cluster(in model: ExploreViewModel, stacked: Bool) -> ExploreCluster? {
        model.mapItems.compactMap { item -> ExploreCluster? in
            if case .cluster(let cluster) = item, cluster.isStacked == stacked { return cluster }
            return nil
        }.first
    }

    @Test func mapItemsHoldAStackedClusterForTheSharedVenue() async throws {
        let (model, _, fixtures) = await clusteredModel()
        let stacked = try #require(cluster(in: model, stacked: true))
        #expect(Set(stacked.events.map(\.id)) == Set(fixtures.stacked.map(\.id)))
        #expect(stacked.title == "2 events at Rogers Place")
    }

    @Test func theSelectedEventIsAPinDrawnLastAndItsClusterMateStaysAPin() async throws {
        let (model, _, fixtures) = await clusteredModel()
        model.selectedEventID = fixtures.stacked[0].id
        #expect(model.mapItems.last == .event(fixtures.stacked[0]))
        #expect(model.mapItems.contains(.event(fixtures.stacked[1])))
        #expect(cluster(in: model, stacked: true) == nil)
    }

    @Test func withoutAMapWidthEveryItemIsAPin() async {
        let (model, _, fixtures) = await clusteredModel()
        model.mapWidth = 0
        #expect(model.mapItems.count == fixtures.stacked.count + fixtures.zoomable.count + 1)
        #expect(model.mapItems.allSatisfy { if case .event = $0 { true } else { false } })
    }

    @Test func tappingAZoomableClusterMovesTheCameraAndKeepsTheSelection() async throws {
        let (model, _, fixtures) = await clusteredModel(selecting: nil)
        model.selectedEventID = fixtures.lone.id
        let zoomable = try #require(cluster(in: model, stacked: false))
        let before = model.position
        model.selectCluster(zoomable.id)
        #expect(model.position.rect != nil)
        #expect(model.position != before)
        #expect(model.selectedEventID == fixtures.lone.id)
        #expect(model.stack == nil)
    }

    @Test func tappingAStackedClusterOpensTheVenueListAndLeavesTheCamera() async throws {
        let (model, _, fixtures) = await clusteredModel(selecting: nil)
        model.selectedEventID = fixtures.lone.id
        model.panelDetent = .full
        let stacked = try #require(cluster(in: model, stacked: true))
        let before = model.position
        model.selectCluster(stacked.id)
        #expect(model.stack?.title == "2 events at Rogers Place")
        #expect(model.stack?.eventIDs == fixtures.stacked.map(\.id))
        #expect(model.selectedEventID == nil)
        #expect(model.panelDetent == .middle)
        #expect(model.position == before)
        #expect(model.listEvents.map(\.id) == fixtures.stacked.map(\.id))
    }

    @Test func theVenueListSurvivesDetailAndClosesOnX() async throws {
        let (model, _, fixtures) = await clusteredModel()
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        model.selectFromList(fixtures.stacked[0].id)
        model.closeDetail()
        #expect(model.stack != nil)
        model.closeStack()
        #expect(model.stack == nil)
        #expect(model.listEvents.count == 5)
    }

    @Test func anEmptyMapTapAndAFilterChangeClearTheVenueList() async throws {
        let (model, _, _) = await clusteredModel()
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        model.mapSelectionChanged(to: nil)
        #expect(model.stack == nil)

        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        model.toggleCategory(.concert)
        #expect(model.stack == nil)
    }

    @Test func aRefetchPrunesTheVenueListToTheMembersThatRemain() async throws {
        let fixtures = clusterFixtures()
        let all = fixtures.stacked + fixtures.zoomable + [fixtures.lone]
        let repository = StubExploreRepository([.success(all), .success([fixtures.stacked[1], fixtures.lone]), .success([fixtures.lone])])
        let model = makeModel(repository)
        model.mapWidth = 393
        model.cameraDidChange(to: ExploreViewModel.edmontonRegion)
        await model.refetchTask?.value
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)

        model.retry()
        await model.refetchTask?.value
        #expect(model.stack?.eventIDs == [fixtures.stacked[1].id])
        #expect(model.stack?.title == "1 event at Rogers Place")

        model.retry()
        await model.refetchTask?.value
        #expect(model.stack == nil)
    }

    // MARK: Location

    @Test func theLocationRowShowsUnlessLocationIsAllowedOrAVenueListIsOpen() async throws {
        #expect(makeModel(StubExploreRepository(), locationAccess: { .denied }).showsLocationRow)
        #expect(makeModel(StubExploreRepository(), locationAccess: { .notDetermined }).showsLocationRow)
        #expect(!makeModel(StubExploreRepository(), locationAccess: { .allowed }).showsLocationRow)

        let (model, _, _) = await clusteredModel(locationAccess: { .denied })
        #expect(model.showsLocationRow)
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        #expect(!model.showsLocationRow)
    }

    @Test func gainingLocationRefetchesTheSameBoxPastTheCacheAndAllowedToAllowedDoesNot() async throws {
        var access = ExploreLocationAccess.denied
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository, locationAccess: { access })
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(repository.queries.count == 1)

        access = .allowed
        model.refreshLocationAccess()
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(repository.queries[1].minLatitude == repository.queries[0].minLatitude)
        #expect(!model.showsLocationRow)

        model.refreshLocationAccess()
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
    }

    // MARK: Cluster and location edge cases (QA)

    @Test func aClusterIdThatIsNotOnTheMapDoesNothing() async {
        let (model, _, _) = await clusteredModel()
        let before = model.position
        model.panelDetent = .full
        model.selectCluster("no-such-cluster")
        #expect(model.position == before)
        #expect(model.stack == nil)
        #expect(model.panelDetent == .full)
    }

    @Test func tappingAZoomableClusterLeavesThePanelAndThePinsAlone() async throws {
        let (model, _, _) = await clusteredModel()
        model.panelDetent = .peek
        model.selectCluster(try #require(cluster(in: model, stacked: false)).id)
        #expect(model.panelDetent == .peek)
        #expect(model.stack == nil)
        #expect(model.selectedEventID == nil)
    }

    @Test func zoomingTheCameraInSplitsTheZoomableClusterAndKeepsTheStackedOne() async throws {
        let (model, _, fixtures) = await clusteredModel()
        #expect(cluster(in: model, stacked: false) != nil)
        let pair = fixtures.zoomable
        let zoomed = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 53.6013, longitude: -113.40),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
        model.cameraDidChange(to: zoomed)
        await model.refetchTask?.value
        #expect(cluster(in: model, stacked: false) == nil)
        #expect(pair.allSatisfy { model.mapItems.contains(.event($0)) })

        let rogers = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 53.5469, longitude: -113.4979),
            span: MKCoordinateSpan(latitudeDelta: 0.0005, longitudeDelta: 0.0005)
        )
        model.cameraDidChange(to: rogers)
        await model.refetchTask?.value
        #expect(cluster(in: model, stacked: true) != nil)
    }

    @Test func theVenueListSurvivesCameraChanges() async throws {
        let (model, _, _) = await clusteredModel()
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        model.cameraDidChange(to: ExploreViewModel.edmontonRegion)
        await model.refetchTask?.value
        #expect(model.stack != nil)
    }

    @Test func selectingAStackedMemberLeavesTheOtherAPinAndTheVenueListOpen() async throws {
        let (model, _, fixtures) = await clusteredModel()
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        model.selectFromList(fixtures.stacked[1].id)
        #expect(model.stack?.eventIDs == fixtures.stacked.map(\.id))
        #expect(model.mapItems.last == .event(fixtures.stacked[1]))
        #expect(model.mapItems.contains(.event(fixtures.stacked[0])))
    }

    @Test func notDeterminedToAllowedRefetchesAndAllowedToDeniedBringsTheRowBackWithoutAFetch() async throws {
        var access = ExploreLocationAccess.notDetermined
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository, locationAccess: { access })
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(model.showsLocationRow)

        access = .allowed
        model.refreshLocationAccess()
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(!model.showsLocationRow)

        access = .denied
        model.refreshLocationAccess()
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(model.showsLocationRow)
    }

    @Test func deniedToDeniedDoesNotRefetch() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository, locationAccess: { .denied })
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.refreshLocationAccess()
        await model.refetchTask?.value
        #expect(repository.queries.count == 1)
        #expect(model.showsLocationRow)
    }

    @Test func gainingLocationBeforeAnyCameraReportDoesNotFetch() async {
        var access = ExploreLocationAccess.denied
        let repository = StubExploreRepository()
        let model = makeModel(repository, locationAccess: { access })
        access = .allowed
        model.refreshLocationAccess()
        await model.refetchTask?.value
        #expect(repository.queries.isEmpty)
        #expect(!model.showsLocationRow)
    }

    @Test func startReadsThePermissionAndRefetchesWhenItWasGrantedMeanwhile() async {
        var access = ExploreLocationAccess.denied
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository, locationAccess: { access })
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(model.showsLocationRow)

        access = .allowed
        await model.start()
        await model.refetchTask?.value
        #expect(!model.showsLocationRow)
        #expect(repository.queries.count >= 2)
    }

    @Test func gainingLocationDropsTheCacheSoAnEarlierRegionRefetches() async {
        var access = ExploreLocationAccess.denied
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository, locationAccess: { access })
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.cameraDidChange(to: region(latitude: 53.7))
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)

        access = .allowed
        model.refreshLocationAccess()
        await model.refetchTask?.value
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        // The first region was cached before the permission changed; the cache was emptied, so it asks again.
        #expect(repository.queries.count == 4)
    }

    @Test func aPinOutsideTheVenueListClosesItAndOneInsideKeepsIt() async throws {
        let (model, _, fixtures) = await clusteredModel()
        model.selectCluster(try #require(cluster(in: model, stacked: true)).id)
        model.mapSelectionChanged(to: fixtures.stacked[0].id)
        #expect(model.stack != nil)
        model.mapSelectionChanged(to: fixtures.lone.id)
        #expect(model.stack == nil)
        #expect(model.selectedEventID == fixtures.lone.id)
    }

    @Test func aResultFetchedWithoutAPointWhileAllowedIsNotCached() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        var point: CLLocationCoordinate2D?
        let model = makeModel(repository, userLocation: { point }, locationAccess: { .allowed })
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(model.cachedRegionCount == 0)

        point = CLLocationCoordinate2D(latitude: 53.5, longitude: -113.5)
        model.retry()
        await model.refetchTask?.value
        #expect(model.cachedRegionCount == 1)
    }

    // MARK: Search bar

    @Test(arguments: ["suggest", "typing", "results"])
    func cancelSearchReturnsToIdleAndLeavesThePinsAndFiltersAlone(start: String) async throws {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.toggleCategory(.concert)
        await model.refetchTask?.value
        let (events, items, filters, queryCount) = (model.events, model.mapItems, model.filters, repository.queries.count)
        switch start {
        case "suggest": model.search.isFieldFocused = true
        case "typing": model.search.isFieldFocused = true; model.search.query = "dan"
        default: model.search.pickArtist(SearchFixtures.danielCaesar)
        }
        model.cancelSearch()
        #expect(model.search.mode == .idle)
        #expect(model.search.query == "")
        #expect(model.events == events)
        #expect(model.mapItems == items)
        #expect(model.filters == filters)
        #expect(repository.queries.count == queryCount)
    }

    // MARK: Search

    @Test func typingFetchesTheBoxWithTheTrimmedTerm() async throws {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "  fever "
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        let query = try #require(repository.queries.last)
        #expect(query.text == "fever")
        #expect(query.minLatitude == repository.queries[0].minLatitude)
    }

    @Test func twoQuickEditsFetchOnceWithTheLastTerm() async throws {
        let repository = StubExploreRepository()
        let model = makeModel(repository, debounce: .milliseconds(50))
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "f"
        model.searchText = "fe"
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(repository.queries.last?.text == "fe")
    }

    @Test func whitespaceOnlyEditDoesNotRefetch() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "fever"
        await model.refetchTask?.value
        model.searchText = "fever "
        await model.refetchTask?.value
        model.searchText = " "
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
    }

    @Test func termChangeClearsSelectionAndStack() async {
        let event = makeEvent("A")
        let repository = StubExploreRepository([.success([event])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.selectedEventID = event.id
        model.searchText = "a"
        #expect(model.selectedEventID == nil)
        #expect(model.stack == nil)
    }

    @Test func clearingRestoresEventsFromTheCache() async {
        let first = makeEvent("A")
        let second = makeEvent("B")
        let repository = StubExploreRepository([.success([first]), .success([second])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "x"
        await model.refetchTask?.value
        #expect(model.events == [second])
        model.clearSearch()
        await model.refetchTask?.value
        #expect(model.events == [first])
        #expect(repository.queries.count == 2)
        #expect(model.filters.text == "")
    }

    @Test func fetchKeyIncludesTheTerm() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "a"
        await model.refetchTask?.value
        model.searchText = "b"
        await model.refetchTask?.value
        model.searchText = "a"
        await model.refetchTask?.value
        // Unfiltered, "a" and "b": the second "a" comes from the cache.
        #expect(repository.queries.count == 3)
    }

    @Test func chipsKeepTheTermAndTheTermKeepsTheChips() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "fever"
        await model.refetchTask?.value
        model.toggleCategory(.concert)
        await model.refetchTask?.value
        #expect(repository.queries.last?.text == "fever")
        #expect(repository.queries.last?.categories == [.concert])
        model.searchText = "fevers"
        await model.refetchTask?.value
        #expect(model.filters.categories == [.concert])
        #expect(repository.queries.last?.categories == [.concert])
        model.clearCategories()
        #expect(model.filters.text == "fevers")
    }

    @Test func submitRunsThePendingFetchNow() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository, debounce: .seconds(60))
        model.cameraDidChange(to: region())
        model.submitSearch()
        await model.refetchTask?.value
        model.searchText = "fever"
        model.submitSearch()
        await model.refetchTask?.value
        #expect(repository.queries.count == 2)
        #expect(repository.queries.last?.text == "fever")
    }

    @Test func typingBeforeTheFirstCameraChangeDoesNotFetch() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.searchText = "fever"
        await model.refetchTask?.value
        #expect(repository.queries.isEmpty)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(repository.queries.first?.text == "fever")
    }

    @Test func cameraChangeKeepsTheTerm() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "fever"
        await model.refetchTask?.value
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(repository.queries.last?.text == "fever")
        #expect(repository.queries.last?.minLatitude == 54.45)
    }

    @Test func emptyCopyNamesTheTerm() async {
        let repository = StubExploreRepository([.success([])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(model.status == .empty)
        #expect(model.emptyTitle == "No events here yet")
        #expect(model.emptyMessage == "Try another filter, or zoom out on the map.")
        model.searchText = "zzz"
        await model.refetchTask?.value
        #expect(model.emptyTitle == "No matches for “zzz”")
        #expect(model.emptyMessage == "Check the spelling, try another filter, or zoom out on the map.")
        #expect(model.searchAnnouncement == "No matches for “zzz”")
    }

    @Test func announcesOnceForATermResultButNotForCameraFetches() async {
        let repository = StubExploreRepository([.success([makeEvent("A")])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        #expect(model.searchAnnouncementTrigger == 0)
        model.searchText = "a"
        await model.refetchTask?.value
        #expect(model.searchAnnouncementTrigger == 1)
        #expect(model.searchAnnouncement == "1 event in this area")
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.searchAnnouncementTrigger == 1)
    }

    @Test func lastTermWinsWhenAnEarlierFetchIsInFlight() async {
        let first = makeEvent("A")
        let second = makeEvent("B")
        let repository = StubExploreRepository([.success([]), .success([first]), .success([second])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        repository.gateNextCalls(1)
        model.searchText = "a"
        await waitUntil { repository.queries.count == 2 }
        model.searchText = "b"
        await model.refetchTask?.value
        repository.releaseAll()
        for _ in 0..<20 { await Task.yield() }
        #expect(model.events == [second])
        #expect(repository.queries.last?.text == "b")
    }

    @Test func submitWithNothingPendingDoesNotResendTheRequest() async {
        let repository = StubExploreRepository()
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.submitSearch()
        await model.refetchTask?.value
        #expect(repository.queries.count == 1)
    }

    @Test func aFailedTermFetchDoesNotAnnounceTheNextCameraResult() async {
        let repository = StubExploreRepository([.success([]), .failure(StubFailure()), .success([makeEvent("A")])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "a"
        await model.refetchTask?.value
        #expect(model.status == .failed)
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.searchAnnouncementTrigger == 0)
    }

    @Test func emptyCopyNamesTheTermTheResultsWereFetchedWith() async {
        let repository = StubExploreRepository([.success([])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        repository.gateNextCalls(1)
        model.searchText = "zzz"
        await waitUntil { repository.queries.count == 2 }
        #expect(model.emptyTitle == "No events here yet")
        repository.releaseAll()
        await model.refetchTask?.value
        #expect(model.emptyTitle == "No matches for “zzz”")
    }

    // MARK: Suggestions

    private func makeSuggestingModel(
        _ repository: StubExploreRepository, clock: TestClock = TestClock(),
        userLocation: @escaping () -> CLLocationCoordinate2D? = { nil }
    ) -> ExploreViewModel {
        makeModel(repository, clock: clock, userLocation: userLocation)
    }

    @Test func aTermUnderThreeCharactersMakesNoSuggestionRequest() async {
        let repository = StubExploreRepository()
        let model = makeSuggestingModel(repository)
        model.searchText = "ni"
        await model.suggestTask?.value
        #expect(repository.searchQueries.isEmpty)
        #expect(model.suggestions == .hidden)
    }

    @Test func threeCharactersSearchWithTheTrimmedTermFiltersOriginAndLimit() async throws {
        let repository = StubExploreRepository()
        repository.searchResults = [.success([makeEvent("Night Fever")])]
        let model = makeSuggestingModel(repository, userLocation: { CLLocationCoordinate2D(latitude: 53.5412, longitude: -113.4938) })
        model.toggleCategory(.club)
        model.setDates(model.todayRange)
        model.searchText = " nig "
        await model.suggestTask?.value
        let query = try #require(repository.searchQueries.last)
        #expect(repository.searchQueries.count == 1)
        #expect(query.text == "nig")
        #expect(query.categories == [.club])
        #expect(query.from != nil && query.to != nil)
        #expect(query.nearLatitude == 53.54)
        #expect(query.nearLongitude == -113.49)
        #expect(query.limit == 5)
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.map(\.name) == ["Night Fever"])
    }

    @Test func typingFastSearchesOnlyForTheLastTerm() async throws {
        let repository = StubExploreRepository()
        let model = makeSuggestingModel(repository)
        model.searchText = "nig"
        model.searchText = "nigh"
        model.searchText = "night"
        await model.suggestTask?.value
        #expect(repository.searchQueries.map(\.text) == ["night"])
    }

    @Test func aStaleSuggestionResponseIsDiscarded() async {
        let repository = StubExploreRepository()
        repository.searchResults = [.success([makeEvent("Old")]), .success([makeEvent("New")])]
        repository.gateNextSearches(1)
        let model = makeSuggestingModel(repository)
        model.searchText = "old"
        await waitUntil { repository.searchQueries.count == 1 }
        model.searchText = "new"
        await model.suggestTask?.value
        repository.releaseSearches()
        for _ in 0..<20 { await Task.yield() }
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.map(\.name) == ["New"])
    }

    @Test func withoutAUserLocationTheMapCentreIsTheOriginAndDistancesAreDropped() async throws {
        var near = makeEvent("Near")
        near.distanceMeters = 900
        let repository = StubExploreRepository()
        repository.searchResults = [.success([near])]
        let model = makeSuggestingModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5, longitude: -113.5))
        model.searchText = "new"
        await model.suggestTask?.value
        let query = try #require(repository.searchQueries.first)
        #expect(query.nearLatitude == 53.5)
        #expect(query.nearLongitude == -113.5)
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.first?.distanceMeters == nil)
    }

    @Test func aUserLocationKeepsTheServerDistances() async {
        var near = makeEvent("Near")
        near.distanceMeters = 900
        let repository = StubExploreRepository()
        repository.searchResults = [.success([near])]
        let model = makeSuggestingModel(repository, userLocation: { CLLocationCoordinate2D(latitude: 53.5, longitude: -113.5) })
        model.searchText = "new"
        await model.suggestTask?.value
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.first?.distanceMeters == 900)
    }

    @Test func noRowsMeansNoMatchesAndAnErrorHidesTheDropdownQuietly() async {
        let repository = StubExploreRepository()
        repository.searchResults = [.success([]), .failure(StubFailure())]
        let model = makeSuggestingModel(repository)
        model.searchText = "zzz"
        await model.suggestTask?.value
        #expect(model.suggestions == .noMatches("zzz"))

        model.searchText = "zzzz"
        await model.suggestTask?.value
        #expect(model.suggestions == .hidden)
        #expect(model.toast == nil)
        #expect(model.status != .failed)
    }

    @Test func theSuggestionCacheServesBackspacingAndExpiresAfterSixtySeconds() async {
        let repository = StubExploreRepository()
        repository.searchResults = [.success([makeEvent("A")])]
        let clock = TestClock()
        let model = makeSuggestingModel(repository, clock: clock)
        model.searchText = "nig"
        await model.suggestTask?.value
        model.searchText = "nigh"
        await model.suggestTask?.value
        model.searchText = "nig"
        await model.suggestTask?.value
        #expect(repository.searchQueries.map(\.text) == ["nig", "nigh"])

        clock.date.addTimeInterval(61)
        model.searchText = "nigh"
        await model.suggestTask?.value
        #expect(repository.searchQueries.count == 3)
    }

    @Test func aFilterChangeRefetchesSuggestionsWithTheNewFilters() async throws {
        let repository = StubExploreRepository()
        let model = makeSuggestingModel(repository)
        model.searchText = "nig"
        await model.suggestTask?.value
        model.toggleCategory(.festival)
        await model.suggestTask?.value
        #expect(repository.searchQueries.count == 2)
        #expect(try #require(repository.searchQueries.last).categories == [.festival])
    }

    @Test func shortOrClearedTextHidesAndCancelsTheSuggestions() async {
        let repository = StubExploreRepository()
        repository.searchResults = [.success([makeEvent("A")])]
        repository.gateNextSearches(1)
        let model = makeSuggestingModel(repository)
        model.searchText = "nig"
        await waitUntil { repository.searchQueries.count == 1 }
        model.searchText = "ni"
        #expect(model.suggestions == .hidden)
        repository.releaseSearches()
        for _ in 0..<20 { await Task.yield() }
        #expect(model.suggestions == .hidden)

        model.searchText = "nig"
        await model.suggestTask?.value
        model.clearSearch()
        #expect(model.suggestions == .hidden)
    }

    @Test func aCameraChangeDoesNotCancelPendingSuggestions() async {
        let repository = StubExploreRepository()
        repository.searchResults = [.success([makeEvent("A")])]
        repository.gateNextSearches(1)
        let model = makeSuggestingModel(repository)
        model.searchText = "nig"
        await waitUntil { repository.searchQueries.count == 1 }
        model.cameraDidChange(to: region(latitude: 54.5))
        repository.releaseSearches()
        await model.suggestTask?.value
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.count == 1)
    }

    @Test func theAnnouncementBumpsOncePerAppliedResultAndCountsRows() async {
        let repository = StubExploreRepository()
        repository.searchResults = [
            .success([makeEvent("A")]), .success([makeEvent("A"), makeEvent("B"), makeEvent("C")]), .success([]),
        ]
        let model = makeSuggestingModel(repository)
        model.searchText = "nig"
        await model.suggestTask?.value
        #expect(model.suggestionsAnnouncementTrigger == 1)
        #expect(model.suggestionsAnnouncement == "1 matching event")
        model.searchText = "nigh"
        await model.suggestTask?.value
        #expect(model.suggestionsAnnouncementTrigger == 2)
        #expect(model.suggestionsAnnouncement == "3 matching events")
        model.searchText = "night"
        await model.suggestTask?.value
        #expect(model.suggestionsAnnouncement == "No events match “night”")
    }

    // MARK: Selecting a suggestion

    /// A model with suggestions showing `far` (outside the loaded area, which holds `local`).
    private func modelWithFarSuggestion(
        local: ExploreEvent, far: ExploreEvent
    ) async -> (ExploreViewModel, StubExploreRepository) {
        let repository = StubExploreRepository([.success([local])])
        repository.searchResults = [.success([far])]
        let model = makeSuggestingModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "far"
        await model.suggestTask?.value
        return (model, repository)
    }

    private func farEvent(latitude: Double = 60.0, longitude: Double = -100.0) -> ExploreEvent {
        var event = makeEvent("Far Fest")
        event = ExploreEvent(
            id: event.id, name: event.name, category: .concert, venueName: "Venue",
            latitude: latitude, longitude: longitude, startsAt: event.startsAt
        )
        return event
    }

    @Test func selectingAnOutOfAreaSuggestionInjectsSelectsAndFliesThere() async throws {
        let far = farEvent()
        let (model, _) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        #expect(model.events.filter { $0.id == far.id }.count == 1)
        #expect(model.selectedEventID == far.id)
        #expect(model.stack == nil)
        #expect(model.panelDetent == .middle)
        let target = try #require(model.position.region)
        #expect(target.center.latitude == 60.0)
        #expect(target.center.longitude == -100.0)
        #expect(target.span.latitudeDelta <= 0.12)
        #expect(target.span.longitudeDelta <= 0.2)
    }

    @Test func theInjectedEventSurvivesAnAreaResultWhoseBoxContainsIt() async {
        let far = farEvent()
        let (model, repository) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        repository.results = [.success([makeEvent("Elsewhere")])]
        model.cameraDidChange(to: region(latitude: 60.0, longitude: -100.0))
        await model.refetchTask?.value
        #expect(model.selectedEventID == far.id)
        #expect(model.events.filter { $0.id == far.id }.count == 1)
    }

    @Test func panningAwayFromTheInjectedEventClosesItsDetail() async {
        let far = farEvent()
        let (model, repository) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        repository.results = [.success([makeEvent("Elsewhere")])]
        model.cameraDidChange(to: region(latitude: 40.0, longitude: -100.0))
        await model.refetchTask?.value
        #expect(model.selectedEventID == nil)
        #expect(!model.events.contains { $0.id == far.id })
    }

    @Test func aServerRowForTheInjectedEventWinsWithoutDuplicating() async {
        let far = farEvent()
        let (model, repository) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        var server = far
        server.friendsGoingCount = 2
        repository.results = [.success([server])]
        model.cameraDidChange(to: region(latitude: 60.0, longitude: -100.0))
        await model.refetchTask?.value
        #expect(model.events.filter { $0.id == far.id }.count == 1)
        #expect(model.selectedEvent?.friendsGoingCount == 2)
    }

    @Test func closingTheDetailDropsTheInjectedRowAtTheNextResult() async {
        let far = farEvent()
        let (model, repository) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        model.closeDetail()
        repository.results = [.success([makeEvent("Elsewhere")])]
        model.cameraDidChange(to: region(latitude: 60.0, longitude: -100.0))
        await model.refetchTask?.value
        #expect(!model.events.contains { $0.id == far.id })
    }

    @Test func selectingASuggestionAlreadyInTheAreaDoesNotDuplicateIt() async {
        let local = makeEvent("Local")
        let (model, _) = await modelWithFarSuggestion(local: local, far: local)
        model.selectSuggestion(local.id)
        #expect(model.events.filter { $0.id == local.id }.count == 1)
        #expect(model.selectedEventID == local.id)
    }

    @Test func goingOnAnInjectedEventPatchesItAndSurvivesTheMerge() async {
        let far = farEvent()
        let (model, repository) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        model.toggleGoing(far.id)
        await model.writeTask?.value
        #expect(model.selectedEvent?.myStatus == .going)
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.first?.myStatus == .going)

        repository.results = [.success([makeEvent("Elsewhere")])]
        model.cameraDidChange(to: region(latitude: 60.0, longitude: -100.0))
        await model.refetchTask?.value
        #expect(model.selectedEvent?.myStatus == .going)
    }

    @Test func tappingASuggestionWhileAnAreaFetchIsInFlightKeepsTheSelection() async {
        let far = farEvent()
        let repository = StubExploreRepository([.success([makeEvent("Local")])])
        repository.searchResults = [.success([far])]
        let model = makeSuggestingModel(repository)
        model.cameraDidChange(to: region())
        await model.refetchTask?.value
        model.searchText = "far"
        await model.suggestTask?.value
        // an area fetch for the old box is held
        repository.gateNextCalls(1)
        model.cameraDidChange(to: region(latitude: 53.6))
        await waitUntil { repository.queries.count == 2 }
        model.selectSuggestion(far.id)
        repository.releaseAll()
        for _ in 0..<20 { await Task.yield() }
        #expect(model.selectedEventID == far.id)
        #expect(model.events.contains { $0.id == far.id })
        #expect(!model.isLoading)
    }

    @Test func aPatchReachesTheSuggestionCacheSoRefocusingShowsIt() async {
        let far = farEvent()
        let (model, repository) = await modelWithFarSuggestion(local: makeEvent("Local"), far: far)
        model.selectSuggestion(far.id)
        model.toggleGoing(far.id)
        await model.writeTask?.value
        // type something else, then back to the same term: served from the cache, with the patch
        model.searchText = "farm"
        await model.suggestTask?.value
        model.searchText = "far"
        await model.suggestTask?.value
        #expect(repository.searchQueries.map(\.text) == ["far", "farm"])
        guard case .results(let rows) = model.suggestions else { Issue.record("expected results"); return }
        #expect(rows.first?.myStatus == .going)
    }
}
