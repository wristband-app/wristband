//
//  PeopleSearchStore.swift
//  wristband
//
//  F9-05: search and city suggestions for people. Shared by the onboarding Friends step
//  and the Search sheet.
//

import Foundation
import Observation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "PeopleSearchStore")

@MainActor @Observable
final class PeopleSearchStore {

    enum Phase: Equatable { case idle, loading, loaded, failed }

    static let limit = 20

    private(set) var results: [PersonResult] = []
    private(set) var suggestions: [PersonResult] = []
    private(set) var suggestionsCity: String?
    private(set) var phase: Phase = .idle
    private(set) var lastTerm: String?

    @ObservationIgnored private let searcher: any PeopleSearching
    @ObservationIgnored private let currentUserID: @MainActor @Sendable () -> UUID?
    @ObservationIgnored private let debounce: Duration

    init(
        searcher: (any PeopleSearching)? = nil,
        debounce: Duration = .milliseconds(300),
        currentUserID: @escaping @MainActor @Sendable () -> UUID? = {
            SupabaseClientProvider.shared?.auth.currentUser?.id
        }
    ) {
        self.searcher = searcher ?? SupabasePeopleSearch(client: SupabaseClientProvider.shared)
        self.debounce = debounce
        self.currentUserID = currentUserID
    }

    var isLoading: Bool { phase == .loading }
    var isEmptyResult: Bool { phase == .loaded && lastTerm != nil && results.isEmpty }
    var errorMessage: String? { phase == .failed ? "Couldn't load people. Check your connection." : nil }

    /// Short or empty queries clear the results and make no call. A result is applied only if
    /// it is still the latest requested term, and a cancelled call (next keystroke) drops it.
    func search(_ raw: String) async {
        guard let term = PeopleSearchQuery.term(from: raw), let me = currentUserID() else {
            lastTerm = nil
            results = []
            phase = .idle
            return
        }
        lastTerm = term
        phase = .loading
        do {
            try await Task.sleep(for: debounce)
            // Callers may not cancel (Search fires a Task per keystroke): a newer term means skip the call.
            guard !Task.isCancelled, lastTerm == term else { return }
            let found = try await searcher.search(term, excluding: me, limit: Self.limit)
            guard !Task.isCancelled, lastTerm == term else { return }
            results = found.filter { $0.id != me }
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            guard lastTerm == term else { return }
            logger.error("People search failed: \(error)")
            results = []
            phase = .failed
        }
    }

    /// Silent on failure: the step falls back to its hint.
    func loadSuggestions() async {
        guard let me = currentUserID() else { return }
        do {
            guard let city = try await searcher.myCity(me)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !city.isEmpty else { return }
            let found = try await searcher.nearby(city: city, excluding: me, limit: Self.limit)
            suggestions = found.filter { $0.id != me }
            suggestionsCity = suggestions.isEmpty ? nil : city
        } catch {
            logger.error("People suggestions failed: \(error)")
        }
    }
}
