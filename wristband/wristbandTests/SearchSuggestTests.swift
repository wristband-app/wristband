//
//  SearchSuggestTests.swift
//  wristbandTests
//
//  The suggest card's data: suggested artists, recents, and the model helpers the cards read.
//

import Foundation
import SwiftUI
import Testing
@testable import wristband

@MainActor
@Suite("SearchSuggest")
struct SearchSuggestTests {

    private func make(_ repository: StubSearchRepository = StubSearchRepository()) -> SearchViewModel {
        let defaults = UserDefaults(suiteName: "SearchSuggestTests.\(UUID())") ?? .standard
        return SearchViewModel(
            repository: repository, recents: RecentSearchesStore(defaults: defaults, key: RecentSearchesStore.mapDefaultsKey), debounce: .zero
        )
    }

    @Test func suggestedArtistsLoadOnce() async {
        let repository = StubSearchRepository()
        repository.suggestedResult = .success(SearchFixtures.suggestedArtists)
        let search = make(repository)
        await search.loadSuggestedArtists()
        await search.loadSuggestedArtists()
        #expect(repository.suggestedCalls == 1)
        #expect(search.suggested.count == SearchFixtures.suggestedArtists.count)
    }

    @Test func aFailedLoadHidesTheSectionAndRetriesNextTime() async {
        let repository = StubSearchRepository()
        repository.suggestedResult = .failure(StubSearchRepository.Failure())
        let search = make(repository)
        await search.loadSuggestedArtists()
        #expect(search.suggestedState == .failed)
        #expect(search.suggested.isEmpty)
        repository.suggestedResult = .success(SearchFixtures.suggestedArtists)
        await search.loadSuggestedArtists()
        #expect(search.suggestedState == .loaded)
        #expect(repository.suggestedCalls == 2)
    }

    @Test func reasonText() {
        func reason(_ friend: FriendRef) -> String { SuggestedArtist(artist: SearchFixtures.danielCaesar, reason: .friendLoves(friend: friend)).reasonText }
        #expect(reason(FriendRef(id: UUID(), displayName: "Maya Chen", username: "maya")) == "Maya loves")
        #expect(reason(FriendRef(id: UUID(), displayName: nil, username: "maya")) == "maya loves")
        #expect(reason(FriendRef(id: UUID(), displayName: nil, username: nil)) == "A friend loves")
        #expect(SuggestedArtist(artist: SearchFixtures.danielCaesar, reason: .nearYou).reasonText == "Near you")
        #expect(SuggestedArtist(artist: SearchFixtures.danielCaesar, reason: .onTour).reasonText == "On tour")
    }

    @Test func suggestedArtistAccessibilityLabel() {
        let onTour = SuggestedArtist(artist: ArtistRef(id: UUID(), name: "Daniel Caesar", onTour: true), reason: .onTour)
        #expect(onTour.accessibilityLabel == "Daniel Caesar, On tour, playing live soon")
        let near = SuggestedArtist(artist: ArtistRef(id: UUID(), name: "Dijon"), reason: .nearYou)
        #expect(near.accessibilityLabel == "Dijon, Near you")
    }

    @Test func liveBadgeStopsGrowingAtTheCap() {
        func height(of view: some View, _ size: DynamicTypeSize) -> CGFloat {
            let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, size))
            host.view.layoutIfNeeded()
            return host.sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude)).height
        }
        let badge = SuggestedArtistLiveBadge()
        #expect(height(of: badge, .accessibility3) == height(of: badge, SuggestedArtistLiveBadge.largestTextSize))
        // The same label without the cap does grow, so the equality above is the cap's doing.
        let unclamped = Text("LIVE").wbType(.clusterCount)
        #expect(height(of: unclamped, .accessibility3) > height(of: unclamped, SuggestedArtistLiveBadge.largestTextSize))
        #expect(height(of: badge, .large) > 0)
    }

    @Test func pickArtistSavesTheNameToRecentsWithoutDuplicates() {
        let search = make()
        search.recents.add("daniel caesar")
        search.pickArtist(SearchFixtures.danielCaesar)
        #expect(search.recents.recent == ["Daniel Caesar"])
    }

    @Test func recentRowsShowAtMostThree() {
        let search = make()
        ["a", "b", "c", "d"].forEach(search.recents.add)
        #expect(search.recentRows == ["d", "c", "b"])
    }

    @Test func useRecentRefillsKeepsFocusAndEntersTyping() async {
        let repository = StubSearchRepository([.success([])])
        let search = make(repository)
        search.isFieldFocused = true
        search.useRecent("Folk Fest")
        await search.typeaheadTask?.value
        #expect(search.query == "Folk Fest")
        #expect(search.isFieldFocused)
        #expect(search.mode == .typing)
        #expect(repository.queries.count == 1)
    }

    @Test func clearRecentsEmptiesTheStore() {
        let search = make()
        search.recents.add("x")
        search.clearRecents()
        #expect(search.recents.recent.isEmpty)
    }

    @Test func artistRefFromHits() {
        let hits = SearchFixtures.hits
        #expect(hits[0].artistRef?.name == "Daniel Caesar")
        #expect(hits[3].artistRef?.name == "Daniel Caesar")
        #expect(hits[4].artistRef == nil)
    }

    @Test func showDayFormatting() throws {
        let english = Locale(identifier: "en_US")
        let day = try #require(ShowDay(isoDate: "2026-08-03"))
        #expect(day.monthAbbreviation(locale: english) == "AUG")
        #expect(day.dayText == "03")
        #expect(try #require(ShowDay(isoDate: "2026-08-13")).dayText == "13")
    }

    @Test func hitAccessibilityLabel() {
        let english = Locale(identifier: "en_US")
        let hits = SearchFixtures.hits
        #expect(hits[0].accessibilityLabel(locale: english) == "Daniel Caesar, Artist, On tour")
        #expect(hits[3].accessibilityLabel(locale: english) == "Daniel Caesar, Edmonton, Rogers Place, Past show, Thursday, August 13, 2026")
        #expect(hits[4].accessibilityLabel(locale: english) == "Danforth Music Hall, Venue, Toronto")
    }
}
