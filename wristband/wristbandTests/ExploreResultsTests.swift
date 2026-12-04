//
//  ExploreResultsTests.swift
//  wristbandTests
//
//  Explore with an artist's results showing: the pin swap and restore, the camera fits, the capsule and map taps.
//

import CoreLocation
import Foundation
import MapKit
import SwiftUI
import Testing
@testable import wristband

@MainActor
@Suite("ExploreResults")
struct ExploreResultsTests {

    private let shows = SearchFixtures.danielCaesarShows
    private let paris = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 48.85, longitude: 2.35), span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.2))

    private func makeModel(
        search: StubSearchRepository? = nil, region: MKCoordinateRegion? = ExploreViewModel.edmontonRegion
    ) async -> (ExploreViewModel, StubSearchRepository) {
        let repository = search ?? StubSearchRepository()
        if search == nil { repository.artistShowsResults = [.success(shows)] }
        let model = ExploreViewModel(
            repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil }, debounce: .zero,
            now: { ExploreFixtures.reference }, userLocation: { nil }, locationAccess: { .allowed }, searchRepository: repository,
            recentSearches: RecentSearchesStore(defaults: UserDefaults(suiteName: "ExploreResultsTests.\(UUID())") ?? .standard, key: RecentSearchesStore.mapDefaultsKey),
            searchDebounce: .zero
        )
        model.mapWidth = 393
        if let region {
            model.cameraDidChange(to: region)
            await model.refetchTask?.value
        }
        return (model, repository)
    }

    private func enter(_ model: ExploreViewModel) async {
        model.search.pickArtist(SearchFixtures.danielCaesar)
        await model.resultsTask?.value
    }

    private func rect(_ model: ExploreViewModel) -> MKMapRect? { model.position.rect }

    @Test func enteringResultsClearsSelectionStackAndGoesMiddle() async {
        let (model, _) = await makeModel()
        model.panelDetent = .full
        model.selectedEventID = model.events.first?.id
        await enter(model)
        #expect(model.selectedEventID == nil && model.stack == nil && model.panelDetent == .middle)
    }

    @Test func pinsSwapToResultDatesAfterLoad() async throws {
        let (model, _) = await makeModel()
        let exploreEvents = model.events
        await enter(model)
        var singles: Set<UUID> = []
        var clustered: Set<UUID> = []
        for item in model.mapItems {
            switch item {
            case .event(let event): singles.insert(event.id)
            case .cluster(let cluster): clustered.formUnion(cluster.events.map(\.id))
            }
        }
        // Toronto, Calgary and Edmonton are lone pins; the two Vancouver dates share a cluster.
        #expect(singles == [try fixtureShow(0).id, try fixtureShow(1).id, try fixtureShow(2).id])
        #expect(clustered == [try fixtureShow(3).id, try fixtureShow(4).id])
        #expect(model.events == exploreEvents)
    }

    @Test func initialFitUsesRectAroundInRegionDates() async throws {
        let (model, _) = await makeModel()
        await enter(model)
        let fitted = try #require(rect(model))
        let edmonton = try #require(try fixtureShow(1).coordinate)
        #expect(fitted.contains(MKMapPoint(edmonton)))
        // Only the Edmonton date was in view, so the fit is the minimum city frame around it, not a world view.
        #expect(fitted.width < MKMapRect.world.width / 100)
        #expect(model.outsideAreaCount == 4)
    }

    /// 500 dates at Rogers Place: 300 in 2026, 200 in 2025, so the artist is capped and fetched per year.
    private func cappedEdmontonRows() throws -> [ArtistShow] {
        try (0..<500).map { index in
            let year = 2026 - index / 300
            let iso = "\(year)-" + String(format: "%02d-%02d", 1 + (index % 300) / 28, 1 + (index % 300) % 28)
            return ArtistShow(
                id: UUID(), name: "Daniel Caesar", venueName: "Rogers Place", city: "Edmonton", startsAt: .now, day: try ShowDay.require(iso),
                latitude: 53.5469, longitude: -113.4979
            )
        }
    }

    @Test func cappedYearRetryFitsTheCamera() async throws {
        let repository = StubSearchRepository()
        let rows = try cappedEdmontonRows()
        let older = try ArtistShow(
            id: UUID(), name: "Daniel Caesar", venueName: "Rogers Place", city: "Edmonton", startsAt: .now, day: ShowDay.require("2025-03-03"),
            latitude: 53.5469, longitude: -113.4979
        )
        repository.artistShowsResults = [.success(rows), .failure(StubSearchRepository.Failure()), .success([older])]
        let (model, _) = await makeModel(search: repository)
        await enter(model)
        let results = try #require(model.search.artistResults)
        results.selectYear(2025)
        await results.yearTask?.value
        #expect(results.loadState == .failed)
        model.position = .region(ExploreViewModel.edmontonRegion)
        results.retry()
        await model.resultsTask?.value
        let fitted = try #require(rect(model))
        #expect(results.loadState == .loaded && fitted.contains(MKMapPoint(CLLocationCoordinate2D(latitude: 53.5469, longitude: -113.4979))))
    }

    @Test func filterAndDetentChangesNeverMoveTheCamera() async throws {
        let (model, _) = await makeModel(region: paris)
        await enter(model)
        let results = try #require(model.search.artistResults)
        let before = model.position
        results.period = .past
        results.nearMe = true
        model.panelDetent = .full
        model.panelDetent = .peek
        #expect(model.position == before)
    }

    @Test func initialFitKeepsCameraWhenNoneInRegion() async {
        let (model, _) = await makeModel(region: paris)
        await enter(model)
        #expect(rect(model) == nil)
        #expect(model.outsideAreaCount == 5 && model.showsAreaCapsule)
    }

    @Test func initialFitSkippedWhenCameraMovedDuringLoad() async {
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(shows)]
        repository.gateNextArtistShows()
        let (model, _) = await makeModel(search: repository)
        model.search.pickArtist(SearchFixtures.danielCaesar)
        while repository.showQueries.isEmpty { await Task.yield() }
        model.cameraDidChange(to: paris)
        repository.releaseGates()
        await model.resultsTask?.value
        #expect(rect(model) == nil)
    }

    @Test func filterChangeUpdatesPins() async throws {
        let far = StubSearchRepository()
        far.artistShowsResults = [.success(shows)]
        let (model, _) = await makeModel(search: far, region: paris)
        await enter(model)
        let results = try #require(model.search.artistResults)
        results.nearMe = true
        #expect(results.mappedShows.count == 2)
        #expect(model.outsideAreaCount == 2)
    }

    @Test func cancelRestoresExplorePinsWithoutAResultsFetch() async {
        let (model, repository) = await makeModel()
        let before = model.mapItems
        await enter(model)
        model.cancelSearch()
        #expect(model.search.artistResults == nil && model.mapItems == before && repository.showQueries.count == 1)
        #expect(!model.showsAreaCapsule)
    }

    @Test func showOrVenuePickLeavesResults() async throws {
        let (model, _) = await makeModel()
        await enter(model)
        let venue = try #require(SearchFixtures.hits.first { $0.kind == .venue })
        model.pickSearchHit(venue)
        #expect(model.search.artistResults == nil)
    }

    @Test func capsuleHiddenAtFullAndWhileLoadingOrFailed() async {
        let (model, _) = await makeModel(region: paris)
        await enter(model)
        #expect(model.showsAreaCapsule)
        model.panelDetent = .full
        #expect(!model.showsAreaCapsule)
        let failing = StubSearchRepository()
        failing.artistShowsResults = [.failure(StubSearchRepository.Failure())]
        let (failed, _) = await makeModel(search: failing, region: paris)
        await enter(failed)
        #expect(!failed.showsAreaCapsule && failed.mapItems.isEmpty && rect(failed) == nil)
    }

    @Test func outsideCountRecomputesOnCameraChange() async {
        let (model, _) = await makeModel(region: paris)
        await enter(model)
        #expect(model.outsideAreaCount == 5)
        model.cameraDidChange(to: ExploreViewModel.edmontonRegion)
        #expect(model.outsideAreaCount == 4)
    }

    @Test func fitAllSetsRectAroundEveryMappedFilteredDate() async throws {
        let (model, _) = await makeModel(region: paris)
        await enter(model)
        model.fitAllResultDates()
        let fitted = try #require(rect(model))
        for show in shows { #expect(fitted.contains(MKMapPoint(try #require(show.coordinate)))) }
    }

    @Test func pinTapInResultsOpensShow() async throws {
        let (model, repository) = await makeModel()
        repository.eventResult = .success(Event(id: (try fixtureShow(1)).id, name: "x", venueName: "v", venueCity: nil, startsAt: .now, year: 2026, source: "s", sourceId: "i"))
        await enter(model)
        model.mapSelectionChanged(to: (try fixtureShow(1)).id)
        await model.search.artistResults?.openTask?.value
        #expect(repository.eventIDs == [(try fixtureShow(1)).id] && model.search.artistResults?.pushedEvent != nil)
    }

    @Test func stackedClusterRevealsRowsWithoutCameraChange() async throws {
        let (model, _) = await makeModel(region: ExploreViewModel.edmontonRegion)
        let vancouver = MKCoordinateRegion(center: try #require((try fixtureShow(3)).coordinate), span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.2))
        model.cameraDidChange(to: vancouver)
        await enter(model)
        let before = rect(model)
        let cluster = model.mapItems.compactMap { item -> ExploreCluster? in
            if case .cluster(let cluster) = item { cluster } else { nil }
        }.first
        let stacked = try #require(cluster)
        model.panelDetent = .peek
        model.selectCluster(stacked.id)
        #expect(model.search.artistResults?.scrollTarget == (try fixtureShow(4)).id && model.panelDetent == .middle)
        let after = rect(model)
        #expect(before != nil && after != nil)
        if let before, let after { #expect(MKMapRectEqualToRect(before, after)) }
    }

    @Test func successfulRetryFitsTheCamera() async throws {
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.failure(StubSearchRepository.Failure()), .success(shows)]
        let (model, _) = await makeModel(search: repository)
        await enter(model)
        #expect(rect(model) == nil)
        let results = try #require(model.search.artistResults)
        results.retry()
        await model.resultsTask?.value
        let fitted = try #require(rect(model))
        #expect(fitted.contains(MKMapPoint(try #require(try fixtureShow(1).coordinate))))
    }

    @Test func resultClustersSayDates() async throws {
        let (model, _) = await makeModel()
        await enter(model)
        let cluster = try #require(model.mapItems.compactMap { item -> ExploreCluster? in
            if case .cluster(let cluster) = item { cluster } else { nil }
        }.first)
        #expect(cluster.title == "2 dates at Rogers Arena" && cluster.accessibilityLabel() == "2 dates at Rogers Arena")
    }
}
