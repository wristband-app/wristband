//
//  SearchViewModelTests.swift
//  wristbandTests
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("SearchViewModel")
struct SearchViewModelTests {

    private let id = SearchFixtures.danielCaesarID

    private func makeSearch(_ repository: StubSearchRepository = StubSearchRepository()) -> SearchViewModel {
        let defaults = UserDefaults(suiteName: "SearchViewModelTests.\(UUID())") ?? .standard
        return SearchViewModel(
            repository: repository, recents: RecentSearchesStore(defaults: defaults, key: RecentSearchesStore.mapDefaultsKey), debounce: .zero
        )
    }

    private struct Row: Sendable, CustomTestStringConvertible {
        let from: SearchMode
        let event: SearchEvent
        let expected: SearchMode
        var testDescription: String { "\(from) + \(event) -> \(expected)" }
    }

    private static let artist = SearchFixtures.danielCaesarID
    private static let rows: [Row] = [
        Row(from: .idle, event: .focused(queryIsEmpty: true), expected: .suggest),
        Row(from: .idle, event: .focused(queryIsEmpty: false), expected: .typing),
        Row(from: .idle, event: .unfocused, expected: .idle),
        Row(from: .idle, event: .queryChanged(isEmpty: false), expected: .idle),
        Row(from: .idle, event: .queryChanged(isEmpty: true), expected: .idle),
        Row(from: .idle, event: .artistPicked(artist), expected: .results(artistID: artist)),
        Row(from: .idle, event: .cancelled, expected: .idle),
        Row(from: .suggest, event: .focused(queryIsEmpty: true), expected: .suggest),
        Row(from: .suggest, event: .unfocused, expected: .idle),
        Row(from: .suggest, event: .queryChanged(isEmpty: false), expected: .typing),
        Row(from: .suggest, event: .queryChanged(isEmpty: true), expected: .suggest),
        Row(from: .suggest, event: .artistPicked(artist), expected: .results(artistID: artist)),
        Row(from: .suggest, event: .cancelled, expected: .idle),
        Row(from: .typing, event: .focused(queryIsEmpty: false), expected: .typing),
        Row(from: .typing, event: .unfocused, expected: .typing),
        Row(from: .typing, event: .queryChanged(isEmpty: false), expected: .typing),
        Row(from: .typing, event: .queryChanged(isEmpty: true), expected: .suggest),
        Row(from: .typing, event: .artistPicked(artist), expected: .results(artistID: artist)),
        Row(from: .typing, event: .cancelled, expected: .idle),
        Row(from: .results(artistID: artist), event: .focused(queryIsEmpty: false), expected: .typing),
        Row(from: .results(artistID: artist), event: .unfocused, expected: .results(artistID: artist)),
        Row(from: .results(artistID: artist), event: .queryChanged(isEmpty: false), expected: .typing),
        Row(from: .results(artistID: artist), event: .queryChanged(isEmpty: true), expected: .suggest),
        Row(from: .results(artistID: artist), event: .artistPicked(artist), expected: .results(artistID: artist)),
        Row(from: .results(artistID: artist), event: .cancelled, expected: .idle),
    ]

    @Test(arguments: rows) private func transitionTable(row: Row) {
        #expect(row.from.next(on: row.event) == row.expected)
    }

    @Test func focusingTheEmptyFieldEntersSuggestAndRaisesTheFlags() {
        let search = makeSearch()
        #expect(!search.showsCancel && !search.hidesFilterRow && !search.showsWash && !search.hidesTabBar)
        search.isFieldFocused = true
        #expect(search.mode == .suggest)
        #expect(search.showsCancel && search.hidesFilterRow && search.showsWash && search.hidesTabBar)
    }

    @Test func typingAndClearingMoveBetweenSuggestAndTyping() {
        let search = makeSearch()
        search.isFieldFocused = true
        search.query = "dan"
        #expect(search.mode == .typing)
        search.query = "   "
        #expect(search.mode == .suggest)
        search.query = "d"
        search.clear()
        #expect(search.mode == .suggest)
        #expect(search.query == "")
    }

    @Test func pickArtistSetsTheNameEntersResultsAndDropsFocus() {
        let search = makeSearch()
        search.isFieldFocused = true
        search.query = "dan"
        search.pickArtist(SearchFixtures.danielCaesar)
        #expect(search.query == "Daniel Caesar")
        #expect(search.mode == .results(artistID: id))
        #expect(!search.isFieldFocused && !search.showsWash && !search.hidesTabBar)
        #expect(search.showsCancel && search.hidesFilterRow)
    }

    @Test func focusingInResultsGoesToTypingAndKeepsTheQuery() {
        let search = makeSearch()
        search.pickArtist(SearchFixtures.danielCaesar)
        search.isFieldFocused = true
        #expect(search.mode == .typing)
        #expect(search.query == "Daniel Caesar")
    }

    @Test func clearingInResultsGoesToSuggest() {
        let search = makeSearch()
        search.pickArtist(SearchFixtures.danielCaesar)
        search.clear()
        #expect(search.mode == .suggest)
    }

    @Test(arguments: ["suggest", "typing focused", "typing unfocused", "results"])
    func cancelFromEveryModeReturnsToIdleAndClearsEverything(start: String) {
        let search = makeSearch()
        switch start {
        case "suggest": search.isFieldFocused = true
        case "typing focused": search.isFieldFocused = true; search.query = "dan"
        case "typing unfocused": search.isFieldFocused = true; search.query = "dan"; search.isFieldFocused = false
        default: search.pickArtist(SearchFixtures.danielCaesar)
        }
        search.cancel()
        #expect(search.mode == .idle)
        #expect(search.query == "")
        #expect(!search.isFieldFocused && !search.showsCancel && !search.hidesFilterRow)
    }

    @Test func unfocusingSuggestGoesIdleAndUnfocusingTypingKeepsTyping() {
        let search = makeSearch()
        search.isFieldFocused = true
        search.isFieldFocused = false
        #expect(search.mode == .idle)
        search.isFieldFocused = true
        search.query = "dan"
        search.isFieldFocused = false
        #expect(search.mode == .typing)
    }

    // MARK: Results ownership

    private func artistRef(_ name: String = "Daniel Caesar") -> ArtistRef { ArtistRef(id: UUID(), name: name) }

    @Test func pickArtistCreatesResultsForThatArtistAndSavesOneRecent() {
        let search = makeSearch()
        let artist = artistRef()
        search.pickArtist(artist)
        #expect(search.artistResults?.artist == artist)
        #expect(search.recents.recent == ["Daniel Caesar"])
    }

    @Test func cancelClearsResults() {
        let search = makeSearch()
        search.pickArtist(artistRef())
        search.cancel()
        #expect(search.artistResults == nil)
    }

    @Test func pickingAnotherArtistReplacesAndCancelsTheOld() {
        let search = makeSearch()
        search.pickArtist(artistRef())
        let first = search.artistResults
        search.pickArtist(artistRef("Dijon"))
        #expect(search.artistResults !== first && search.artistResults?.artist.name == "Dijon")
        #expect(first?.loadTask == nil)
    }

    @Test func refocusAndClearKeepResults() {
        let search = makeSearch()
        search.pickArtist(artistRef())
        search.isFieldFocused = true
        search.clear()
        #expect(search.artistResults != nil)
    }
}
