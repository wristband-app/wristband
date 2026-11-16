//
//  UsernameSuggestionsTests.swift
//  wristbandTests
//
//  Tests for the generateSuggestions(from:) pure function (F1-04).
//  Spec: .pipeline/f1-username/spec.md § Testing Strategy
//

import Testing
@testable import wristband

@Suite("Username suggestions — generateSuggestions")
struct UsernameSuggestionsTests {

    @Test("generates the three canonical suffixes in order")
    func canonicalSuffixes() {
        #expect(generateSuggestions(from: "jordan") == ["jordan27", "jordan_live", "jordan.1"])
    }

    @Test("drops candidates that exceed 20 characters")
    func dropsLongCandidates() {
        // 18-char seed: +27 = 20 (ok), +_live = 23 (dropped), +.1 = 20 (ok)
        let seed = String(repeating: "a", count: 18)
        let result = generateSuggestions(from: seed)
        #expect(result == [seed + "27", seed + ".1"],
                "Only 20-char or shorter candidates should survive: \(result)")
    }

    @Test("20-char seed produces no candidates")
    func maxLengthSeedProducesNone() {
        let seed = String(repeating: "a", count: 20)
        #expect(generateSuggestions(from: seed).isEmpty)
    }

    @Test("dots and underscores in seed pass the regex")
    func seedWithSpecialCharsPassesRegex() {
        // "j.k" (3 chars): all three suffixes are within 20 chars and valid.
        let result = generateSuggestions(from: "j.k")
        #expect(result == ["j.k27", "j.k_live", "j.k.1"])
    }

    @Test("returns at most three suggestions")
    func returnsAtMostThree() {
        #expect(generateSuggestions(from: "abc").count <= 3)
    }
}
