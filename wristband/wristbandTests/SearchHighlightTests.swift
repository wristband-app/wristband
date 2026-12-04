//
//  SearchHighlightTests.swift
//  wristbandTests
//

import Foundation
import Testing
@testable import wristband

@Suite("SearchHighlight")
struct SearchHighlightTests {

    private func seg(_ text: String, _ match: Bool = false) -> SearchHighlight.Segment { .init(text: text, isMatch: match) }
    private let english = Locale(identifier: "en_US")

    @Test func caseInsensitivePrefix() {
        #expect(SearchHighlight.segments(of: "Daniel Caesar", matching: "DAN", locale: english) == [seg("Dan", true), seg("iel Caesar")])
    }

    @Test func diacriticInsensitiveBothWays() {
        #expect(SearchHighlight.segments(of: "Beyoncé", matching: "beyonce", locale: english) == [seg("Beyoncé", true)])
        #expect(SearchHighlight.segments(of: "Cafe Tacvba", matching: "café", locale: english) == [seg("Cafe", true), seg(" Tacvba")])
    }

    @Test func multipleAndNonOverlappingMatches() {
        #expect(SearchHighlight.segments(of: "Dan Daniels", matching: "dan", locale: english) == [seg("Dan", true), seg(" "), seg("Dan", true), seg("iels")])
        #expect(SearchHighlight.segments(of: "banana", matching: "ana", locale: english) == [seg("b"), seg("ana", true), seg("na")])
    }

    @Test(arguments: [("Mk.gee", "dan"), ("Mk.gee", "  "), ("Dan", "daniel")])
    func noMatchIsOneUnmarkedSegment(title: String, query: String) {
        #expect(SearchHighlight.segments(of: title, matching: query, locale: english) == [seg(title)])
    }

    @Test func matchInsideAShowTitle() {
        #expect(SearchHighlight.segments(of: "Daniel Caesar · Edmonton", matching: "edm", locale: english)
            == [seg("Daniel Caesar · "), seg("Edm", true), seg("onton")])
    }

    @Test func queryIsTrimmed() {
        #expect(SearchHighlight.segments(of: "Daniel", matching: "  dan ", locale: english) == [seg("Dan", true), seg("iel")])
    }

    @Test(arguments: [("Daniel Caesar", "dan"), ("Beyoncé", "beyonce"), ("banana", "ana"), ("🎸 Dan 🎸", "dan"), ("Cafe\u{301} Dan", "cafe"), ("", "x")])
    func segmentsJoinBackToTheTitle(title: String, query: String) {
        #expect(SearchHighlight.segments(of: title, matching: query, locale: english).map(\.text).joined() == title)
    }
}
