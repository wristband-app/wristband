//
//  ArtistsStepViewModel.swift
//  wristband
//
//  F9-03b: state for the artists step. Nothing is written until Continue, and only the diff.
//

import Foundation
import Observation
import OSLog

private nonisolated let logger = Logger(subsystem: "com.wristband.wristband", category: "ArtistsStep")

@MainActor
@Observable
final class ArtistsStepViewModel {

    nonisolated enum Phase: Equatable { case idle, loading, searching, saving }

    static let minimumPicks = 3
    static let saveErrorMessage = "We couldn't save your artists. Check your connection and try again."
    private static let featuredLimit = 18
    private static let remoteLimit = 20
    private static let resultLimit = 30

    var query = ""
    private(set) var selected: [String] = []
    private(set) var featured: [ArtistSuggestion] = []
    private(set) var searchResults: [ArtistSuggestion] = []
    private(set) var phase: Phase = .idle
    private(set) var searchFailed = false
    private(set) var saveError: String?
    private(set) var loaded: Set<String> = []

    /// Remembers photo URLs seen in featured/search results so selected artists keep their photos.
    private var knownArtists: [String: ArtistSuggestion] = [:]
    /// Per-session cache of remote search responses keyed by normalized query.
    private var searchCache: [String: [ArtistSuggestion]] = [:]

    private let store: any FavouriteArtistsStoring
    private let userID: UUID?
    private let debounce: Duration

    init(store: any FavouriteArtistsStoring, userID: UUID?, debounce: Duration = .milliseconds(200)) {
        self.store = store
        self.userID = userID
        self.debounce = debounce
    }

    // MARK: - Derived

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSearchActive: Bool { trimmedQuery.count >= ArtistCatalog.minimumQueryLength }

    private var baseCatalog: [ArtistSuggestion] {
        featured.isEmpty ? ArtistCatalog.featured.map { ArtistSuggestion(name: $0) } : featured
    }

    /// Artists the grid shows: search matches, or the featured catalog with picked extras first.
    var gridItems: [ArtistSuggestion] {
        if isSearchActive { return searchResults }
        let catalog = baseCatalog
        let catalogKeys = Set(catalog.map { $0.name.lowercased() })
        let extras = selected
            .filter { !catalogKeys.contains($0.lowercased()) }
            .map { name in knownArtists[name.lowercased()] ?? ArtistSuggestion(name: name) }
        return extras + catalog
    }

    var gridNames: [String] { gridItems.map(\.name) }

    var showsSkeleton: Bool {
        phase == .loading || (phase == .searching && searchResults.isEmpty)
    }

    var showsNoResults: Bool { isSearchActive && searchResults.isEmpty && phase != .searching }
    var canContinue: Bool { selected.count >= Self.minimumPicks && phase != .saving && phase != .loading }
    var controlsLocked: Bool { phase == .saving }

    var ctaTitle: String {
        if phase == .saving { return "Saving\u{2026}" }
        let missing = Self.minimumPicks - selected.count
        return missing > 0 ? "Pick \(missing) more" : "Continue with \(selected.count)"
    }

    /// Spoken once a search settles; nil otherwise.
    var resultAnnouncement: String? {
        guard isSearchActive, phase == .idle else { return nil }
        return searchResults.isEmpty ? "No artists match" : "\(searchResults.count) artists"
    }

    func isSelected(_ name: String) -> Bool { index(of: name) != nil }

    private func index(of name: String) -> Int? {
        selected.firstIndex { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func remember(_ items: [ArtistSuggestion]) {
        for item in items where item.primaryPhotoURL != nil {
            knownArtists[item.name.lowercased()] = item
        }
    }

    // MARK: - Actions

    func toggle(_ name: String) {
        guard !controlsLocked else { return }
        if let position = index(of: name) {
            selected.remove(at: position)
        } else {
            selected.append(name)
        }
    }

    /// Preselects the caller's saved rows and loads featured artists with photos in parallel.
    func load() async {
        guard let userID else { return }
        phase = .loading
        async let savedTask: [String]? = {
            do {
                return try await store.load(userID: userID)
            } catch FavouriteArtistsStoreError.unavailable {
                logger.info("favourite_artists is not available yet; starting empty")
                return nil
            } catch {
                logger.error("Artists load failed: \(error)")
                return nil
            }
        }()
        async let featuredTask: [ArtistSuggestion] = {
            do {
                return try await store.loadFeaturedArtists(limit: Self.featuredLimit)
            } catch {
                logger.info("Featured artists load failed; using fallback catalog: \(error)")
                return []
            }
        }()
        let (savedNames, featuredArtists) = await (savedTask, featuredTask)
        if let savedNames {
            loaded = Set(savedNames)
            selected = ArtistCatalog.distinctValid(savedNames + selected)
        }
        if !featuredArtists.isEmpty {
            featured = featuredArtists
            remember(featuredArtists)
        }
        phase = .idle
        // A query typed while loading was skipped by queryChanged; run it now.
        if isSearchActive { await queryChanged() }
    }

    /// Driven by `.task(id: query)`; cancellation on the next keystroke is the debounce.
    func queryChanged() async {
        searchFailed = false
        let text = trimmedQuery
        guard text.count >= ArtistCatalog.minimumQueryLength else {
            searchResults = []
            if phase == .searching { phase = .idle }
            return
        }
        let local = baseCatalog.filter { $0.name.localizedCaseInsensitiveContains(text) }
        let remoteQuery = ArtistCatalog.sanitisedQuery(text)
        let cacheKey = remoteQuery.lowercased()

        // Serve cached remote matches immediately without entering `.searching`.
        if let cached = searchCache[cacheKey] {
            searchResults = ArtistCatalog.distinctValidSuggestions(local + cached, limit: Self.resultLimit)
            if phase == .searching { phase = .idle }
            return
        }

        searchResults = local
        guard phase == .idle || phase == .searching else { return }
        phase = .searching
        do {
            try await Task.sleep(for: debounce)
            var remote: [ArtistSuggestion] = []
            if remoteQuery.count >= ArtistCatalog.minimumQueryLength {
                remote = try await store.searchArtists(remoteQuery, limit: Self.remoteLimit)
                remember(remote)
                searchCache[cacheKey] = remote
            }
            guard text == trimmedQuery else { return }
            searchResults = ArtistCatalog.distinctValidSuggestions(local + remote, limit: Self.resultLimit)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, text == trimmedQuery else { return }
            logger.error("Artists search failed: \(error)")
            searchFailed = true
        }
        if phase == .searching { phase = .idle }
    }

    /// True when the step is done and the flow should advance.
    func save() async -> Bool {
        guard phase != .saving, phase != .loading else { return false }
        guard let userID else { return true }
        let add = selected.filter { !loaded.contains($0) }
        let remove = loaded.filter { name in !selected.contains(name) }.sorted()
        guard !add.isEmpty || !remove.isEmpty else { return true }
        phase = .saving
        saveError = nil
        defer { phase = .idle }
        do {
            try await store.save(userID: userID, add: add, remove: remove)
            loaded = Set(selected)
        } catch FavouriteArtistsStoreError.unavailable {
            logger.info("favourite_artists is not available yet; advancing without saving")
        } catch {
            logger.error("Artists save failed: \(error)")
            saveError = Self.saveErrorMessage
            return false
        }
        return true
    }
}
