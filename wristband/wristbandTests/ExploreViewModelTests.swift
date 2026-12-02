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

    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {}
    func myCity() async throws -> String? { try city.get() }
}

private final class TestClock {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
}

// MARK: - Helpers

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
        makeLocationSession: @escaping () -> AnyObject? = { nil }
    ) -> ExploreViewModel {
        ExploreViewModel(
            repository: repository, geocode: geocode, makeLocationSession: makeLocationSession,
            debounce: .zero, cacheLifetime: 60, now: { clock.date }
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

        model.select(first.id)
        #expect(model.selectedEventID == first.id)
        #expect(model.pins.last?.id == first.id)
        model.select(nil)
        #expect(model.selectedEventID == nil)
        #expect(model.pins == [first, second])
    }

    @Test func aRefetchWithoutTheSelectedEventClearsItAndOneWithItKeepsIt() async {
        let kept = makeEvent("A")
        let dropped = makeEvent("B")
        let repository = StubExploreRepository([.success([kept, dropped]), .success([kept]), .success([kept])])
        let model = makeModel(repository)
        model.cameraDidChange(to: region(latitude: 53.5))
        await model.refetchTask?.value
        model.select(kept.id)
        model.cameraDidChange(to: region(latitude: 54.5))
        await model.refetchTask?.value
        #expect(model.selectedEventID == kept.id)

        model.select(dropped.id)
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
        let centre = try #require(centre(of: model))
        #expect(abs(centre.latitude - 51.05) < 0.0001)
        #expect(abs(centre.longitude + 114.07) < 0.0001)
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
        let centre = try #require(centre(of: model))
        #expect(centre.latitude == ExploreViewModel.edmontonCenter.latitude)
        #expect(centre.longitude == ExploreViewModel.edmontonCenter.longitude)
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
}
