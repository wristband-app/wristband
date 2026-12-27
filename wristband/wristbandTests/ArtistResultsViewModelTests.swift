//
//  ArtistResultsViewModelTests.swift
//  wristbandTests
//

import CoreLocation
import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("ArtistResultsViewModel")
struct ArtistResultsViewModelTests {

    private let shows = SearchFixtures.danielCaesarShows

    private func make(
        _ repository: StubSearchRepository, artist: ArtistRef = SearchFixtures.danielCaesar,
        point: CLLocationCoordinate2D? = nil
    ) -> ArtistResultsViewModel {
        ArtistResultsViewModel(artist: artist, repository: repository, nearPoint: { point }, now: { ExploreFixtures.reference })
    }

    private func stub(_ rows: [ArtistShow]? = nil) -> StubSearchRepository {
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(rows ?? shows)]
        return repository
    }

    @Test func recommendationsUseTheVenueDayAndOpenTheRecommendedEvent() async throws {
        let id = UUID()
        let data = Data("""
        [{"id":"\(id)","artist_name":"Cleo Sol","venue_name":"Hall","venue_city":"Edmonton",
          "local_date":"2027-04-19","shared_genre":"neo soul"}]
        """.utf8)
        let repository = stub()
        repository.similarResult = .success(try SearchRPCDecoding.decodeSimilarShows(data))
        repository.eventResult = .success(Event.placeholder(id: id))
        let results = make(repository, point: .init(latitude: 53.5, longitude: -113.5))
        await results.loadRecommendations()
        #expect(repository.similarRequests == [SimilarShowsQuery(artist: results.artist.id, near_lng: -113.5, near_lat: 53.5)])
        let match = try #require(results.recommendations.first)
        #expect(match.day == ShowDay(isoDate: "2027-04-19"))
        #expect(match.venue == "Hall, Edmonton")
        #expect(match.sharedGenre == "neo soul")
        results.openRecommendation(match)
        await results.openTask?.value
        #expect(repository.eventIDs == [id])
        #expect(results.pushedEvent?.id == id)
        #expect(!results.logOnOpen)
    }

    @Test func missingCoordinatesAndUnavailableRecommendationsPreserveArtistDates() async {
        let repository = stub()
        let results = make(repository)
        await results.load()
        let original = results.visibleShows
        await results.loadRecommendations()
        #expect(repository.similarRequests == [SimilarShowsQuery(artist: results.artist.id, near_lng: nil, near_lat: nil)])
        #expect(results.recommendations.isEmpty)
        repository.similarResult = .failure(StubSearchRepository.Failure())
        await results.loadRecommendations()
        #expect(results.recommendations.isEmpty)
        #expect(results.visibleShows == original)
    }

    @Test func genresPreserveLongLabelsAndLimitTheSummaryToThree() async {
        let repository = stub()
        repository.genreResult = .success([" Neo soul ", "", "Alternative R&B", "Contemporary rhythm and blues", "Pop"])
        let results = make(repository)
        await results.loadGenres()
        await results.loadGenres()
        #expect(repository.genreRequests == [results.artist.id])
        #expect(results.genreSummary == "Neo soul · Alternative R&B · Contemporary rhythm and blues")
        #expect(results.loadState == .idle)
    }

    @Test func missingOrUnavailableGenresLeaveShowResultsIntact() async {
        let repository = stub()
        let results = make(repository)
        await results.load()
        let visible = results.visibleShows.map(\.id)
        await results.loadGenres()
        #expect(results.genreSummary == nil)
        repository.genreResult = .failure(SearchRepositoryError.notConfigured)
        await results.loadGenres()
        #expect(results.genreSummary == nil)
        #expect(results.loadState == .loaded)
        #expect(results.visibleShows.map(\.id) == visible)
    }

    /// 500 days, newest first, spread over `yearsBack` years from 2026.
    private func cappedRows(daysPerYear: Int) throws -> [ArtistShow] {
        try (0..<500).map { index in
            let year = 2026 - index / daysPerYear
            let month = 1 + (index % daysPerYear) / 28
            let day = 1 + (index % daysPerYear) % 28
            let iso = "\(year)-" + String(format: "%02d-%02d", min(month, 12), day)
            return ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: try ShowDay.require(iso))
        }
    }

    private func event(_ show: ArtistShow) -> Event {
        Event(id: show.id, name: show.name, venueName: show.venueName, venueCity: show.city, startsAt: show.startsAt, year: 2026, source: "seed", sourceId: "x")
    }

    @Test func loadRequestsOnceWithAllYearsAllPeriodsNewestAndThePoint() async throws {
        let repository = stub()
        let results = make(repository, point: CLLocationCoordinate2D(latitude: 53, longitude: -113))
        await results.load()
        let query = try #require(repository.showQueries.first)
        #expect(repository.showQueries.count == 1)
        #expect(query.year == nil && query.period == .all && !query.nearMe && query.sort == .newest)
        #expect(query.nearLatitude == 53 && query.nearLongitude == -113)
        let noPoint = stub()
        await make(noPoint).load()
        #expect(noPoint.showQueries.first?.nearLatitude == nil)
    }

    @Test func loadDefaultsTo2026AndShowsFiveRows() async {
        let results = make(stub())
        await results.load()
        #expect(results.year == 2026 && results.visibleShows.count == 5 && results.loadState == .loaded)
        #expect(results.headerMeta == "Artist · 5 shows in 2026 · not touring")
        #expect(results.seenText == "You've seen them once" || results.seenText == "You've seen them twice")
        #expect(results.segmentTitle(.upcoming) == "Upcoming 0" && results.segmentTitle(.past) == "Past 5")
    }

    @Test func failedLoadShowsErrorAndRetryRefetches() async {
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.failure(StubSearchRepository.Failure()), .success(shows)]
        let results = make(repository)
        await results.load()
        #expect(results.loadState == .failed && results.visibleShows.isEmpty)
        results.retry()
        await results.loadTask?.value
        #expect(results.loadState == .loaded && repository.showQueries.count == 2)
    }

    @Test func cancelledLoadReturnsToIdle() async {
        let repository = stub()
        repository.gateNextArtistShows()
        let results = make(repository)
        let task = Task { await results.load() }
        while repository.showQueries.isEmpty { await Task.yield() }
        task.cancel()
        repository.releaseGates()
        await task.value
        #expect(results.loadState == .idle)
    }

    @Test func filterChangesNeverRefetchAndNotifyShowsChange() async {
        let repository = stub()
        let results = make(repository)
        await results.load()
        var notifications = 0
        results.onShowsChange = { notifications += 1 }
        results.period = .past
        results.nearMe = true
        results.sort = .closest
        #expect(notifications == 3 && repository.showQueries.count == 1)
        #expect(results.visibleShows.count == 2 && results.countLabel == "2 SHOWS NEAR YOU")
    }

    @Test func truncatedResponseDropsAllYearsAndYearChangeFetchesThatYear() async throws {
        let rows = try cappedRows(daysPerYear: 300)
        let repository = StubSearchRepository()
        let older = ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: try ShowDay.require("2025-03-03"))
        repository.artistShowsResults = [.success(rows), .success([older])]
        let results = make(repository)
        await results.load()
        #expect(results.isTruncated && results.year == 2026 && !results.yearOptions.contains(nil))
        results.selectYear(2025)
        await results.yearTask?.value
        #expect(repository.showQueries.last?.year == 2025)
        #expect(results.shows.map(\.id) == [older.id])
        results.selectYear(2026)
        #expect(repository.showQueries.count == 2)
    }

    @Test func staleYearResponseIsIgnored() async throws {
        let rows = try cappedRows(daysPerYear: 200)
        let stale = ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: try ShowDay.require("2025-01-01"))
        let fresh = ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: try ShowDay.require("2024-01-01"))
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(rows), .success([stale]), .success([fresh])]
        let results = make(repository)
        await results.load()
        repository.gateNextArtistShows()
        results.selectYear(2025)
        let first = results.yearTask
        while repository.showQueries.count < 2 { await Task.yield() }
        results.selectYear(2024)
        await results.yearTask?.value
        repository.releaseGates()
        await first?.value
        #expect(results.shows.map(\.id) == [fresh.id])
    }

    // MARK: Follow

    @Test func followIsOptimisticAndStaysOnSuccess() async {
        let repository = stub()
        let results = make(repository)
        results.toggleFollow()
        #expect(results.isFollowing)
        await results.followTask?.value
        #expect(results.isFollowing && repository.followCalls == [true])
    }

    @Test func followFailureRollsBackAndToasts() async throws {
        let repository = stub()
        repository.followResult = .failure(StubSearchRepository.Failure())
        let results = make(repository)
        var toast: WBToastContent?
        results.onToast = { toast = $0 }
        results.toggleFollow()
        await results.followTask?.value
        #expect(!results.isFollowing && toast?.message == "We couldn't follow Daniel Caesar. Please try again.")
    }

    @Test func secondFollowTapWhileInFlightIsIgnored() async {
        let repository = stub()
        repository.gateFollow()
        let results = make(repository)
        results.toggleFollow()
        results.toggleFollow()
        repository.releaseGates()
        await results.followTask?.value
        #expect(results.isFollowing && repository.followCalls == [true])
    }

    @Test func followingStateComesFromArtistRef() {
        let artist = ArtistRef(id: UUID(), name: "X", isFollowing: true)
        #expect(make(stub(), artist: artist).isFollowing)
    }

    // MARK: Opening

    @Test func openFetchesEventAndPushesWithoutLog() async throws {
        let repository = stub()
        repository.eventResult = .success(event((try fixtureShow(1))))
        let results = make(repository)
        await results.load()
        results.open((try fixtureShow(1)), log: false)
        #expect(results.openingShowID == (try fixtureShow(1)).id)
        await results.openTask?.value
        #expect(results.pushedEvent?.id == (try fixtureShow(1)).id && !results.logOnOpen && results.openingShowID == nil)
    }

    @Test func iWasThereSetsLogOnOpen() async throws {
        let repository = stub()
        repository.eventResult = .success(event((try fixtureShow(0))))
        let results = make(repository)
        results.open((try fixtureShow(0)), log: true)
        await results.openTask?.value
        #expect(results.pushedEvent?.id == (try fixtureShow(0)).id && results.logOnOpen)
    }

    @Test func openFailureToastsAndClearsOpening() async throws {
        let results = make(stub())
        var toast: WBToastContent?
        results.onToast = { toast = $0 }
        results.open((try fixtureShow(0)), log: false)
        await results.openTask?.value
        #expect(toast?.message == "We couldn't open this show. Please try again." && results.openingShowID == nil && results.pushedEvent == nil)
    }

    @Test func secondOpenWhileOpeningIsIgnored() async throws {
        let repository = stub()
        repository.gateEvent()
        repository.eventResult = .success(event((try fixtureShow(0))))
        let results = make(repository)
        results.open((try fixtureShow(0)), log: false)
        results.open((try fixtureShow(1)), log: true)
        repository.releaseGates()
        await results.openTask?.value
        #expect(repository.eventIDs == [(try fixtureShow(0)).id] && !results.logOnOpen)
    }

    // MARK: Reload and reveal

    @Test func reloadKeepsFiltersAndRowsAndFailureKeepsOldRows() async throws {
        let repository = StubSearchRepository()
        var logged = (try fixtureShow(0))
        logged.myScore = 7
        repository.artistShowsResults = [.success(shows), .success([logged]), .failure(StubSearchRepository.Failure())]
        let results = make(repository)
        await results.load()
        results.period = .past
        results.reload()
        await results.reloadTask?.value
        #expect(results.period == .past && results.visibleShows.map(\.id) == [logged.id] && results.loadState == .loaded)
        results.reload()
        await results.reloadTask?.value
        #expect(results.visibleShows.count == 1)
    }

    @Test func revealSetsScrollTargetToNewest() async throws {
        let results = make(stub())
        await results.load()
        results.reveal([(try fixtureShow(3)).id, (try fixtureShow(4)).id])
        #expect(results.scrollTarget == (try fixtureShow(4)).id)
    }

    @Test func emptyStatePriority() async {
        let results = make(stub())
        await results.load()
        #expect(results.emptyState == nil)
        results.period = .past
        results.nearMe = true
        #expect(results.emptyState == nil)
        results.period = .upcoming
        #expect(results.emptyState == .noUpcoming)
        let far = make(stub(SearchFixtures.danielCaesarShowsFarAway))
        await far.load()
        far.nearMe = true
        #expect(far.emptyState == .nothingNear)
        far.nearMe = false
        far.period = .past
        #expect(far.emptyState == nil)
        let none = make(stub([]))
        await none.load()
        #expect(none.emptyState == .noUpcoming)
    }

    @Test func upcomingWithNearMeSaysNothingNearWhenUpcomingDatesAreFar() async throws {
        var upcomingFar = try fixtureShow(1)
        upcomingFar.isPast = false
        upcomingFar.distanceMeters = 900_000
        let results = make(stub([upcomingFar]))
        await results.load()
        results.period = .upcoming
        #expect(results.emptyState == nil)
        results.nearMe = true
        #expect(results.visibleShows.isEmpty && results.emptyState == .nothingNear)
    }

    @Test func upcomingInAPastYearSaysNoneInYearWhenOtherYearsHaveUpcoming() async throws {
        let past = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2026-08-01"), isPast: true)
        let next = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2027-03-01"), isPast: false)
        let results = make(stub([next, past]))
        await results.load()
        // 2027 is the newest year, so the default is All years; pick 2026 and ask for Upcoming.
        results.selectYear(2026)
        results.period = .upcoming
        #expect(results.visibleShows.isEmpty && results.emptyState == .noneInYear)
        results.selectYear(nil)
        results.period = .past
        #expect(results.emptyState == nil)
    }

    @Test func noPastDatesStillSaysNoPast() async throws {
        let next = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2026-12-01"), isPast: false)
        let results = make(stub([next]))
        await results.load()
        results.period = .past
        #expect(results.emptyState == .noPast)
    }

    private func datedShow(_ iso: String, past: Bool, distance: Double) throws -> ArtistShow {
        try ArtistShow(
            id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require(iso), isPast: past, distanceMeters: distance
        )
    }

    @Test func nearMeAndYearSaysNoneInYearWhenAnotherYearHasNearDates() async throws {
        let results = make(stub([try datedShow("2027-03-01", past: false, distance: 1_000), try datedShow("2026-08-01", past: true, distance: 900_000)]))
        await results.load()
        results.selectYear(2026)
        results.period = .upcoming
        results.nearMe = true
        #expect(results.visibleShows.isEmpty && results.emptyState == .noneInYear)
    }

    @Test func nearMeAndYearSaysNothingNearInYearWhenOnlyBothRelaxedHaveDates() async throws {
        let results = make(stub([try datedShow("2027-03-01", past: false, distance: 900_000)]))
        await results.load()
        results.selectYear(2026)
        results.period = .upcoming
        results.nearMe = true
        #expect(results.visibleShows.isEmpty && results.emptyState == .nothingNearInYear)
    }

    @Test func nearMeAndYearStillSaysNothingNearWhenThisYearHasFarDates() async throws {
        let results = make(stub([try datedShow("2026-12-20", past: false, distance: 900_000)]))
        await results.load()
        results.selectYear(2026)
        results.period = .upcoming
        results.nearMe = true
        #expect(results.visibleShows.isEmpty && results.emptyState == .nothingNear)
    }

    @Test func cappedRetryRefetchesTheFailedYear() async throws {
        let rows = try cappedRows(daysPerYear: 300)
        let older = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2025-03-03"))
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(rows), .failure(StubSearchRepository.Failure()), .success([older])]
        let results = make(repository)
        await results.load()
        results.selectYear(2025)
        await results.yearTask?.value
        #expect(results.loadState == .failed)
        await results.retryLoad()
        #expect(repository.showQueries.last?.year == 2025 && repository.showQueries.count == 3)
        #expect(results.loadState == .loaded && results.shows.map(\.id) == [older.id])
    }

    @Test func cachedYearHitCancelsInFlightYearTaskAndRestoresLoadedState() async throws {
        let rows = try cappedRows(daysPerYear: 300)
        let older = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2025-03-03"))
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(rows), .success([older])]
        let results = make(repository)
        await results.load()
        repository.gateNextArtistShows()
        results.selectYear(2025)
        let inFlight = try #require(results.yearTask)
        while repository.showQueries.count < 2 { await Task.yield() }
        #expect(results.loadState == .loading)
        results.selectYear(2026)
        #expect(inFlight.isCancelled)
        #expect(results.loadState == .loaded)
        #expect(!results.visibleShows.isEmpty)
        repository.releaseGates()
        await inFlight.value
        #expect(results.year == 2026 && results.loadState == .loaded && !results.visibleShows.isEmpty)
    }

    @Test func cachedYearHitAfterFailedYearRestoresLoadedState() async throws {
        let rows = try cappedRows(daysPerYear: 300)
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(rows), .failure(StubSearchRepository.Failure())]
        let results = make(repository)
        await results.load()
        results.selectYear(2025)
        await results.yearTask?.value
        #expect(results.loadState == .failed && results.visibleShows.isEmpty)
        results.selectYear(2026)
        #expect(results.loadState == .loaded && !results.visibleShows.isEmpty)
    }

    @Test func cancelledFollowDoesNotToast() async {
        let repository = stub()
        repository.gateFollow()
        repository.followResult = .failure(StubSearchRepository.Failure())
        let results = make(repository)
        var toast: WBToastContent?
        results.onToast = { toast = $0 }
        results.toggleFollow()
        while repository.followCalls.isEmpty { await Task.yield() }
        results.cancelTasks()
        repository.releaseGates()
        await results.followTask?.value
        #expect(toast == nil)

        repository.followResult = .failure(CancellationError())
        results.toggleFollow()
        await results.followTask?.value
        #expect(toast == nil)
    }

    @Test func selectYearCancelsInFlightReloadAndPreventsStaleOverwrite() async throws {
        let rows = try cappedRows(daysPerYear: 300)
        let reloaded = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2026-05-05"))
        let older = try ArtistShow(id: UUID(), name: "A", venueName: "V", startsAt: .now, day: ShowDay.require("2025-03-03"))
        let repository = StubSearchRepository()
        repository.artistShowsResults = [.success(rows), .success([reloaded]), .success([older])]
        let results = make(repository)
        await results.load()
        repository.gateNextArtistShows()
        results.reload()
        let reload = try #require(results.reloadTask)
        while repository.showQueries.count < 2 { await Task.yield() }
        results.selectYear(2025)
        await results.yearTask?.value
        #expect(reload.isCancelled)
        repository.releaseGates()
        await reload.value
        #expect(results.year == 2025 && results.shows.map(\.id) == [older.id])
    }
}
