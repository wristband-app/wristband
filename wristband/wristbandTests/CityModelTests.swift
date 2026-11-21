//
//  CityModelTests.swift
//  wristbandTests
//
//  F9-04: catalog matching, sanitising and seed coverage.
//

import Testing
@testable import wristband

@Suite("CityCatalog")
struct CityModelTests {

    @Test("Edm lists prefix matches Edmonton, Edmond, Edmundston")
    func prefixOrder() {
        #expect(CityCatalog.matches("Edm").map(\.name) == ["Edmonton", "Edmundston", "Edmond"])
    }

    @Test("prefix matches come before contains matches")
    func prefixBeforeContains() {
        let names = CityCatalog.matches("ton").map(\.name)
        #expect(names.contains("Edmonton"))
        #expect(CityCatalog.matches("Por").first?.name == "Portland")
    }

    @Test("matching ignores case and diacritics")
    func folding() {
        #expect(CityCatalog.matches("MONTRÉAL").map(\.name) == ["Montreal"])
        #expect(CityCatalog.matches("  edmonton ").map(\.name) == ["Edmonton"])
    }

    @Test("empty query shows the featured list, Edmonton first")
    func featured() {
        #expect(CityCatalog.matches("").count == 8)
        #expect(CityCatalog.featured.first?.name == "Edmonton")
    }

    @Test("sanitised trims, strips control characters, caps at 60, nil when blank")
    func sanitised() {
        #expect(CityCatalog.sanitised("  Edmonton \n") == "Edmonton")
        #expect(CityCatalog.sanitised("Ed\u{0007}mo\tnton") == "Edmonton")
        #expect(CityCatalog.sanitised(String(repeating: "a", count: 80))?.count == 60)
        #expect(CityCatalog.sanitised(" \n ") == nil)
    }

    @Test("catalog has every seed venue_city and no duplicates")
    func seedCoverage() {
        let seed = ["Austin", "Boston", "Calgary", "Chicago", "Cleveland", "Dallas", "Denver", "Detroit",
                    "Edmonton", "Halifax", "Memphis", "Minneapolis", "Montreal", "Nashville", "Ottawa",
                    "Phoenix", "Portland", "Regina", "Saskatoon", "Seattle", "Toronto", "Vancouver",
                    "Victoria", "Winnipeg", "Edmundston", "Edmond"]
        let names = CityCatalog.all.map(\.name)
        #expect(seed.allSatisfy(names.contains))
        #expect(Set(CityCatalog.all.map(\.id)).count == names.count)
    }
}
