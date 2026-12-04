//
//  RecentSearchesStoreTests.swift
//  wristbandTests
//
//  Unit tests for RecentSearchesStore (F2-02).
//  Each test uses an isolated in-memory UserDefaults suite so tests are
//  independent and do not pollute standard UserDefaults.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Helpers

/// Returns a fresh, isolated UserDefaults suite for each test.
private func freshDefaults(name: String) -> UserDefaults {
    let suite = UserDefaults(suiteName: name)!
    suite.removeObject(forKey: "wb.recentSearches.v1")
    return suite
}

// MARK: - Suite

@MainActor
@Suite("RecentSearchesStore")
struct RecentSearchesStoreTests {

    // MARK: - add: trim and ignore empty

    @Test("add: trims whitespace and ignores empty input")
    func add_trimsAndIgnoresEmpty() {
        let defaults = freshDefaults(name: "tests.rss.trim")
        let store = RecentSearchesStore(defaults: defaults)

        store.add("   ")        // whitespace-only
        store.add("")           // empty string
        store.add("  Trimmed  ") // has whitespace

        #expect(store.recent == ["Trimmed"])
        #expect(defaults.stringArray(forKey: "wb.recentSearches.v1") == ["Trimmed"])
    }

    // MARK: - add: case-insensitive dedupe moves to front

    @Test("add: deduplicates case-insensitively and moves the new form to index 0")
    func add_dedupesCaseInsensitivelyAndMovesToFront() {
        let defaults = freshDefaults(name: "tests.rss.dedupe")
        let store = RecentSearchesStore(defaults: defaults)

        store.add("Night Fever")
        store.add("Folk Fest 2026")
        store.add("night fever")   // duplicate of "Night Fever" — overwrites, moves to front

        #expect(store.recent.first == "night fever", "New casing must be at index 0")
        #expect(store.recent.count == 2, "Duplicate must not add a second entry")
        #expect(!store.recent.contains("Night Fever"), "Old casing must be removed")
        #expect(store.recent.last == "Folk Fest 2026")
    }

    // MARK: - add: cap at 10

    @Test("add: caps the list at 10 entries, dropping the oldest")
    func add_capsAtTen() {
        let defaults = freshDefaults(name: "tests.rss.cap")
        let store = RecentSearchesStore(defaults: defaults)

        for i in 1...12 {
            store.add("Term \(i)")
        }

        #expect(store.recent.count == 10)
        #expect(store.recent.first == "Term 12", "Newest must be first")
        #expect(!store.recent.contains("Term 1"), "Oldest must be dropped")
        #expect(!store.recent.contains("Term 2"), "Second-oldest must be dropped")
    }

    // MARK: - clear

    @Test("clear: empties the in-memory array and removes the UserDefaults key")
    func clear_emptiesMemoryAndDefaults() {
        let defaults = freshDefaults(name: "tests.rss.clear")
        let store = RecentSearchesStore(defaults: defaults)

        store.add("Night Fever")
        store.add("Folk Fest")
        #expect(store.recent.count == 2, "Pre-condition: two entries present")

        store.clear()

        #expect(store.recent.isEmpty)
        #expect(defaults.stringArray(forKey: "wb.recentSearches.v1") == nil ||
                defaults.stringArray(forKey: "wb.recentSearches.v1")!.isEmpty,
                "UserDefaults key must be removed or empty after clear()")
    }

    // MARK: - Persistence across instances

    @Test("persists across instances: a new store created with the same suite sees previously added terms")
    func persistAcrossInstances() {
        let suiteName = "tests.rss.persist"
        let defaultsA = freshDefaults(name: suiteName)
        let storeA = RecentSearchesStore(defaults: defaultsA)

        storeA.add("Night Fever")
        storeA.add("Folk Fest 2026")

        // Release storeA — create a fresh instance backed by the same suite.
        let defaultsB = UserDefaults(suiteName: suiteName)!
        let storeB = RecentSearchesStore(defaults: defaultsB)

        #expect(storeB.recent == ["Folk Fest 2026", "Night Fever"],
                "New instance must read back terms added by the previous instance, newest first")
    }

    @Test("a custom key is separate from the Feed key")
    func aCustomKeyIsSeparateFromTheFeedKey() {
        let defaults = freshDefaults(name: "tests.rss.keys")
        let feed = RecentSearchesStore(defaults: defaults)
        let map = RecentSearchesStore(defaults: defaults, key: RecentSearchesStore.mapDefaultsKey)
        feed.add("feed term")
        map.add("map term")
        #expect(RecentSearchesStore(defaults: defaults).recent == ["feed term"])
        #expect(RecentSearchesStore(defaults: defaults, key: RecentSearchesStore.mapDefaultsKey).recent == ["map term"])
        #expect(RecentSearchesStore.defaultsKey == "wb.recentSearches.v1")
    }
}
