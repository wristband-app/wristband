//
//  ArtistsModelTests.swift
//  wristbandTests
//
//  F9-03b: monogram rule, name filtering and query sanitising.
//

import Testing
@testable import wristband

@Suite("ArtistCatalog")
struct ArtistsModelTests {

    @Test("monogram is the first letter of the first two words")
    func monogram() {
        #expect(ArtistCatalog.monogram(for: "Moth & Wire") == "M&")
        #expect(ArtistCatalog.monogram(for: "Afterglow") == "A")
        #expect(ArtistCatalog.monogram(for: "Night Fever") == "NF")
    }

    @Test("the catalog holds the 12 design artists")
    func featured() {
        #expect(ArtistCatalog.featured.count == 12)
        #expect(ArtistCatalog.featured.first == "Night Fever")
    }

    @Test("distinctValid dedupes case-insensitively, first spelling wins")
    func dedupe() {
        #expect(ArtistCatalog.distinctValid(["Crimson Echo", "crimson echo", "Velvet Machine"])
                == ["Crimson Echo", "Velvet Machine"])
    }

    @Test("distinctValid drops long names and control characters, and caps")
    func filter() {
        let long = String(repeating: "x", count: 101)
        let exact = String(repeating: "y", count: 100)
        #expect(ArtistCatalog.distinctValid([long, "Bad\u{01}Name", "Good", exact]) == ["Good", exact])
        #expect(ArtistCatalog.distinctValid(["a1", "b2", "c3"], limit: 2) == ["a1", "b2"])
    }

    @Test("sanitisedQuery strips PostgREST filter characters")
    func sanitise() {
        #expect(ArtistCatalog.sanitisedQuery(" cr%im_s*o\\n,(x) ") == "crimsonx")
    }
}
