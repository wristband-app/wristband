//
//  SearchTypeaheadTests.swift
//  wristbandTests
//
//  The typeahead fetching: debounce, cancel, scope, the previous rows staying, submit and the states.
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("SearchTypeahead")
struct SearchTypeaheadTests {

    private func make(_ repository: StubSearchRepository, debounce: Duration = .zero) -> SearchViewModel {
        let defaults = UserDefaults(suiteName: "SearchTypeaheadTests.\(UUID())") ?? .standard
        return SearchViewModel(
            repository: repository, recents: RecentSearchesStore(defaults: defaults, key: RecentSearchesStore.mapDefaultsKey),
            debounce: debounce
        )
    }

    private func type(_ search: SearchViewModel, _ text: String) async {
        search.isFieldFocused = true
        search.query = text
        await search.typeaheadTask?.value
    }

    private func hit(_ kind: SearchHitKind, _ title: String) -> SearchHit {
        let id = UUID()
        return SearchHit(id: "\(kind.rawValue):\(id)", kind: kind, entityID: id, title: title, artistID: kind == .venue ? nil : id)
    }

    @Test func twoQuickEditsMakeOneRequestWithTheLastText() async {
        let repository = StubSearchRepository([.success(SearchFixtures.hits)])
        let search = make(repository)
        search.isFieldFocused = true
        search.query = "da"
        search.query = "dan"
        await search.typeaheadTask?.value
        #expect(repository.queries.map(\.text) == ["dan"])
        #expect(repository.queries.first?.limit == 5)
        // Search opens on Artists.
        #expect(repository.queries.first?.kinds == [.artist])
    }

    @Test func anEditCancelsTheInFlightRequestAndItsLateResultNeverApplies() async {
        let old = hit(.artist, "Da Old")
        let new = hit(.artist, "Dan New")
        let repository = StubSearchRepository([.success([old]), .success([new])])
        repository.gateNextSuggests(2)
        let search = make(repository)
        search.isFieldFocused = true
        search.query = "da"
        for _ in 0..<20 where repository.queries.isEmpty { await Task.yield() }
        search.query = "dan"
        for _ in 0..<20 where repository.queries.count < 2 { await Task.yield() }
        repository.releaseAll()
        await search.typeaheadTask?.value
        #expect(search.hits.map(\.title) == ["Dan New"])
        #expect(repository.wasCancelled.first == true)
    }

    @Test func previousHitsStayWhileTheNextRequestRuns() async {
        let repository = StubSearchRepository([.success(SearchFixtures.hits)])
        let search = make(repository)
        await type(search, "da")
        repository.gateNextSuggests(1)
        search.query = "dan"
        for _ in 0..<20 where repository.queries.count < 2 { await Task.yield() }
        #expect(search.typeaheadState == .loading)
        #expect(!search.visibleHits.isEmpty)
        #expect(!search.isFirstLoad)
        repository.releaseAll()
        await search.typeaheadTask?.value
    }

    @Test func debounceWaitsBeforeRequesting() async {
        let repository = StubSearchRepository([.success([])])
        let search = make(repository, debounce: .milliseconds(50))
        search.isFieldFocused = true
        search.query = "da"
        search.query = "dan"
        #expect(repository.queries.isEmpty)
        await search.typeaheadTask?.value
        #expect(repository.queries.count == 1)
    }

    @Test func serverOrderIsPassedThroughAndAtMostFiveAreShown() async {
        let rows = [hit(.venue, "Z venue"), hit(.artist, "A artist"), hit(.show, "M show")] + (0..<4).map { hit(.artist, "Dan \($0)") }
        let search = make(StubSearchRepository([.success(rows)]))
        search.scope = .all
        await type(search, "dan")
        #expect(search.visibleHits.map(\.title) == rows.prefix(5).map(\.title))
    }

    @Test(arguments: [SearchScope.artists, .shows])
    func scopeSendsKindsWithoutDebounceAndFiltersAtOnce(scope: SearchScope) async {
        let rows = [hit(.venue, "V"), hit(.artist, "A"), hit(.show, "S")]
        let repository = StubSearchRepository([.success(rows)])
        let search = make(repository, debounce: .seconds(10))
        search.isFieldFocused = true
        search.query = "dan"
        search.scope = .all
        await search.typeaheadTask?.value
        search.scope = scope
        #expect(search.visibleHits.allSatisfy(scope.matches))
        await search.typeaheadTask?.value
        #expect(repository.queries.last?.kinds == scope.kinds)
    }

    @Test func underTwoCharactersNoRequestAndNoEmptyState() async {
        let repository = StubSearchRepository()
        let search = make(repository)
        await type(search, "d")
        #expect(repository.queries.isEmpty)
        #expect(search.visibleHits.isEmpty)
        #expect(!search.showsNoMatches)
        #expect(!search.showsSearchRow)
    }

    @Test func noHitsShowsNoMatchesAndTheEmptyStateHoldsWhileTheNextKeyLoads() async {
        let repository = StubSearchRepository([.success([])])
        let search = make(repository)
        await type(search, "zzz")
        #expect(search.showsNoMatches)
        #expect(!search.showsSearchRow)
        repository.gateNextSuggests(1)
        search.query = "zzzz"
        for _ in 0..<20 where repository.queries.count < 2 { await Task.yield() }
        #expect(search.showsNoMatches)
        repository.releaseAll()
        await search.typeaheadTask?.value
    }

    @Test func aFailureShowsTheErrorAndRetryRefetches() async {
        let repository = StubSearchRepository([.failure(StubSearchRepository.Failure()), .success(SearchFixtures.hits)])
        let search = make(repository)
        await type(search, "dan")
        #expect(search.typeaheadState == .failed)
        search.retryTypeahead()
        await search.typeaheadTask?.value
        #expect(repository.queries.count == 2)
        // With `search_suggest` failing, Try again goes straight to the full search.
        #expect(repository.queries[1].limit == 20)
        #expect(search.typeaheadState == .loaded)
    }

    @Test func submitWithAnArtistHitPicksIt() async {
        let search = make(StubSearchRepository([.success(SearchFixtures.hits)]))
        await type(search, "dan")
        search.submit()
        #expect(search.mode == .results(artistID: SearchFixtures.danielCaesarID))
        #expect(!search.isFieldFocused)
        #expect(search.recents.recent.first == "Daniel Caesar")
    }

    @Test func submitFlushesAPendingDebounceThenDecides() async {
        let repository = StubSearchRepository([.success(SearchFixtures.hits)])
        let search = make(repository, debounce: .seconds(10))
        search.isFieldFocused = true
        search.query = "dan"
        search.submit()
        await search.typeaheadTask?.value
        #expect(repository.queries.count == 1)
        #expect(search.mode == .results(artistID: SearchFixtures.danielCaesarID))
    }

    @Test func submitWithoutAnArtistRunsTheFullSearch() async {
        let repository = StubSearchRepository([.success([hit(.show, "Dan Show")])])
        let search = make(repository)
        search.scope = .shows
        await type(search, "dan")
        search.submit()
        await search.typeaheadTask?.value
        #expect(repository.queries.last?.limit == 20)
        #expect(search.isExpanded)
        #expect(!search.isFieldFocused)
        #expect(search.showsTypeaheadCard)
        #expect(!search.showsSearchRow)
    }

    @Test func returnWithNoArtistLooksThroughEverything() async {
        let repository = StubSearchRepository([.success([])])
        let search = make(repository)
        await type(search, "folk fest")
        #expect(search.showsNoMatches)
        search.submit()
        await search.typeaheadTask?.value
        #expect(search.scope == .all)
        #expect(repository.queries.last?.kinds == [] && repository.queries.last?.limit == 20)
    }

    @Test func anArtistAndACityListsTheArtistThenTheirShowsThere() async {
        let repository = StubSearchRepository([.success([])])
        repository.leadingArtist = SearchFixtures.danielCaesar
        repository.artistShowsResults = [.success(SearchFixtures.danielCaesarShows)]
        let search = make(repository)
        await type(search, "daniel caesar edm")
        #expect(search.visibleHits.map(\.rowTitle) == ["Daniel Caesar", "Edmonton"])
        #expect(search.visibleHits.map(\.kind) == [.artist, .show])
        // No show there: the ordinary matches only.
        await type(search, "daniel caesar paris")
        #expect(search.visibleHits.isEmpty)
    }

    @Test func typingAnArtistsOwnNameNeverLooksForACity() async {
        let repository = StubSearchRepository([.success([hit(.artist, "Daniel Caesar")])])
        let search = make(repository)
        await type(search, "daniel cae")
        #expect(repository.leadingTexts.isEmpty)
    }

    @Test func theFullSearchAddsExtraShowsWithoutDuplicatesAndSurvivesASuggestFailure() async {
        let shared = hit(.show, "Shared")
        let extra = hit(.show, "Extra")
        let repository = StubSearchRepository([.success([shared]), .success([shared])])
        let search = make(repository)
        search.extraShows = { _ in [shared, extra] }
        search.scope = .shows
        await type(search, "dan")
        search.submit()
        await search.typeaheadTask?.value
        #expect(search.visibleHits.map(\.title) == ["Shared", "Extra"])
        let failing = StubSearchRepository([.success([]), .failure(StubSearchRepository.Failure())])
        let other = make(failing)
        other.extraShows = { _ in [extra] }
        other.scope = .shows
        await type(other, "dan")
        other.submit()
        await other.typeaheadTask?.value
        #expect(other.visibleHits.map(\.title) == ["Extra"])
        #expect(other.typeaheadState == .loaded)
    }

    @Test func aQueryChangeEndsTheFullSearch() async {
        let search = make(StubSearchRepository([.success([hit(.show, "Dan Show")])]))
        search.scope = .shows
        await type(search, "dan")
        search.submit()
        await search.typeaheadTask?.value
        search.query = "dane"
        #expect(!search.isExpanded)
    }

    @Test func unfocusedTypingHidesTheCardUnlessExpanded() async {
        let search = make(StubSearchRepository([.success(SearchFixtures.hits)]))
        await type(search, "dan")
        #expect(search.showsTypeaheadCard)
        search.isFieldFocused = false
        #expect(search.mode == .typing)
        #expect(!search.showsTypeaheadCard)
    }

    @Test func focusingWithTextFetches() async {
        let repository = StubSearchRepository([.success(SearchFixtures.hits)])
        let search = make(repository)
        search.query = "dan"
        #expect(repository.queries.isEmpty)
        search.isFieldFocused = true
        await search.typeaheadTask?.value
        #expect(repository.queries.count == 1)
    }

    @Test func cancelClearsTheTypeahead() async {
        let search = make(StubSearchRepository([.success(SearchFixtures.hits)]))
        search.scope = .shows
        await type(search, "dan")
        search.cancel()
        #expect(search.hits.isEmpty)
        #expect(search.scope == .artists)
        #expect(search.typeaheadState == .idle)
        #expect(search.mode == .idle)
    }

    @Test func theFullSearchSurvivesAScopeChange() async {
        let repository = StubSearchRepository([.success([hit(.venue, "Dan Venue")])])
        let search = make(repository)
        await type(search, "dan")
        search.submit()
        await search.typeaheadTask?.value
        #expect(search.isExpanded)
        search.scope = .shows
        #expect(search.showsTypeaheadCard)
        await search.typeaheadTask?.value
        #expect(search.isExpanded)
        #expect(repository.queries.last?.limit == 20)
        #expect(repository.queries.last?.kinds == [.show])
    }

    @Test func returnAndTryAgainReachTheFullSearchWhenSuggestIsMissing() async {
        let extra = hit(.show, "Extra")
        for retry in [false, true] {
            let repository = StubSearchRepository([.failure(StubSearchRepository.Failure())])
            let search = make(repository)
            search.extraShows = { _ in [extra] }
            await type(search, "dan")
            #expect(search.typeaheadState == .failed)
            if retry { search.retryTypeahead() } else { search.submit() }
            await search.typeaheadTask?.value
            #expect(search.isExpanded)
            #expect(search.typeaheadState == .loaded)
            #expect(search.visibleHits.map(\.title) == ["Extra"])
            #expect(search.showsTypeaheadCard)
        }
    }

    @Test func aShortFailedFullSearchShowsTheErrorNotNoMatches() async {
        let search = make(StubSearchRepository([.failure(StubSearchRepository.Failure())]))
        search.extraShows = { _ in nil }
        await type(search, "da")
        search.submit()
        await search.typeaheadTask?.value
        #expect(search.typeaheadState == .failed)
        #expect(!search.showsNoMatches)
    }
}
