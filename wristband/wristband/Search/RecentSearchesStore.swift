//
//  RecentSearchesStore.swift
//  wristband
//
//  UserDefaults-backed store for recent search terms (F2-02).
//  Persists a plain [String] under the key "wb.recentSearches.v1".
//  Cap: 10 entries. Deduplication: case-insensitive; newest form wins and
//  moves to index 0. No JSON encoding — `UserDefaults.stringArray(forKey:)` suffices.
//
//  The Explore map search keeps its own list under `mapDefaultsKey`, through the `key` parameter.
//
//  F2-03 will call `add(_:)` when the user submits a query.
//  F2-02 reads `recent` to populate the Recent section in `SearchStartView`.
//

import Observation
import Foundation

// MARK: - RecentSearchesStore

/// Persists and vends the list of recent search terms.
///
/// Instantiate via `@State private var recents = RecentSearchesStore()` inside
/// the view that owns the search sheet. Not placed in the app-wide environment.
@MainActor
@Observable
final class RecentSearchesStore {

    // MARK: - Constants

    static let defaultsKey = "wb.recentSearches.v1"
    /// The Explore map search's list, separate from the Feed search's.
    static let mapDefaultsKey = "wb.mapRecentSearches.v1"
    private static let maxCount = 10

    // MARK: - Observed state

    private(set) var recent: [String] = []

    // MARK: - Private

    private let defaults: UserDefaults
    private let key: String

    // MARK: - Init

    init(defaults: UserDefaults = .standard, key: String = RecentSearchesStore.defaultsKey) {
        self.defaults = defaults
        self.key = key
        self.recent = defaults.stringArray(forKey: key) ?? []
    }

    // MARK: - Public API

    /// Adds `term` to the front of the recent list.
    ///
    /// Trims whitespace; ignores empty input. Deduplicates case-insensitively: an
    /// existing match is removed before inserting the new form at the front.
    /// Caps the list at `maxCount` (10), dropping the oldest entries.
    func add(_ term: String) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Case-insensitive dedupe: remove any existing match first.
        recent.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }

        // Insert newest term at the front.
        recent.insert(trimmed, at: 0)

        // Enforce cap.
        if recent.count > Self.maxCount {
            recent = Array(recent.prefix(Self.maxCount))
        }

        defaults.set(recent, forKey: key)
    }

    /// Removes all recent search terms from both memory and UserDefaults.
    func clear() {
        recent = []
        defaults.removeObject(forKey: key)
    }
}
