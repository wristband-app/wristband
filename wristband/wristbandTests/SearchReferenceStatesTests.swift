//
//  SearchReferenceStatesTests.swift
//  wristbandTests
//
//  The three reference states of design/v7/search (suggest, typing "dan", results) built from `SearchFixtures`,
//  the same builders the Explore previews use, so a change to the seed data fails here.
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("SearchReferenceStates")
struct SearchReferenceStatesTests {

    private let locale = Locale(identifier: "en_US")

    @Test func suggest() async throws {
        let search = SearchFixtures.explore().search
        search.isFieldFocused = true
        await search.loadSuggestedArtists()
        #expect(search.mode == .suggest)
        #expect(search.suggested.map(\.artist.name) == ["Daniel Caesar", "Dijon", "Giveon", "Charlotte Day Wilson"])
        #expect(try #require(search.suggested.first).artist.onTour)
        #expect(search.recentRows.count == 3)
    }

    @Test func typingDan() async throws {
        let search = SearchFixtures.exploreTyping().search
        search.scope = .all
        search.isFieldFocused = true
        await search.typeaheadTask?.value
        #expect(search.mode == .typing)
        #expect(search.visibleHits.map(\.title) == [
            "Daniel Caesar", "Danny Brown", "Daniel Caesar · Calgary", "Daniel Caesar · Edmonton", "Danforth Music Hall",
        ])
        #expect(search.showsSearchRow)
        let first = try #require(search.visibleHits.first)
        #expect(SearchHighlight.segments(of: first.title, matching: search.query, locale: locale)
            == [.init(text: "Dan", isMatch: true), .init(text: "iel Caesar", isMatch: false)])
    }

    @Test func results() async throws {
        let (model, settle) = SearchFixtures.exploreResults()
        await settle()
        let results = try #require(model.search.artistResults)
        #expect(results.visibleShows.map { $0.city ?? "" } == ["Vancouver", "Vancouver", "Calgary", "Edmonton", "Toronto"])
        let edmonton = try #require(results.visibleShows.first { $0.city == "Edmonton" })
        #expect(edmonton.myScore == 9 && edmonton.pinLabel(locale: locale) == "Aug 13 · You were there")
        #expect(results.countLabel == "5 SHOWS")
        #expect(results.headerMeta == "Artist · 5 shows in 2026 · not touring")
        #expect(model.outsideAreaCount == 4 && model.showsAreaCapsule)
    }
}
