//
//  ArtistsStepViewModel.swift
//  wristband
//
//  F9-03b: state for the artists step. Nothing is written until Continue, and only the diff.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "ArtistsStep")

@MainActor
@Observable
final class ArtistsStepViewModel {

    nonisolated enum Phase: Equatable { case idle, loading, searching, saving }

    static let minimumPicks = 3
    static let saveErrorMessage = "We couldn't save your artists. Check your connection and try again."
    private static let remoteLimit = 50
    private static let resultLimit = 30

    var query = ""
    private(set) var selected: [String] = []
    private(set) var results: [String] = []
    private(set) var phase: Phase = .idle
    private(set) var searchFailed = false
    private(set) var saveError: String?
    private(set) var loaded: Set<String> = []

    private let store: any FavouriteArtistsStoring
    private let userID: UUID?
    private let debounce: Duration

    init(store: any FavouriteArtistsStoring, userID: UUID?, debounce: Duration = .milliseconds(300)) {
        self.store = store
        self.userID = userID
        self.debounce = debounce
    }

    // MARK: - Derived

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSearchActive: Bool { trimmedQuery.count >= ArtistCatalog.minimumQueryLength }

    /// Names the grid shows: search matches, or the catalog with picked extras first.
    var gridNames: [String] {
        if isSearchActive { return results }
        let extras = selected.filter { name in
            !ArtistCatalog.featured.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        }
        return extras + ArtistCatalog.featured
    }

    var showsNoResults: Bool { isSearchActive && results.isEmpty && phase != .searching }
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
        return results.isEmpty ? "No artists match" : "\(results.count) artists"
    }

    func isSelected(_ name: String) -> Bool { index(of: name) != nil }

    private func index(of name: String) -> Int? {
        selected.firstIndex { $0.caseInsensitiveCompare(name) == .orderedSame }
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

    /// Preselects the caller's saved rows. A missing hosted table or a failure starts empty.
    func load() async {
        guard let userID else { return }
        phase = .loading
        do {
            let names = try await store.load(userID: userID)
            loaded = Set(names)
            selected = ArtistCatalog.distinctValid(names + selected)
        } catch FavouriteArtistsStoreError.unavailable {
            logger.info("favourite_artists is not available yet; starting empty")
        } catch {
            logger.error("Artists load failed: \(error)")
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
            results = []
            if phase == .searching { phase = .idle }
            return
        }
        let local = ArtistCatalog.featured.filter { $0.localizedCaseInsensitiveContains(text) }
        results = local
        guard phase == .idle || phase == .searching else { return }
        phase = .searching
        do {
            try await Task.sleep(for: debounce)
            let remoteQuery = ArtistCatalog.sanitisedQuery(text)
            var remote: [String] = []
            if remoteQuery.count >= ArtistCatalog.minimumQueryLength {
                remote = try await store.searchNames(remoteQuery, limit: Self.remoteLimit)
            }
            guard text == trimmedQuery else { return }
            results = ArtistCatalog.distinctValid(local + remote, limit: Self.resultLimit)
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
