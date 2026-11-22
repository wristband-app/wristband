//
//  EventsStore.swift
//  wristband
//
//  Observable store for event search results (F2-01).
//  Owns last-in-wins task cancellation and a configurable debounce (F2-03,
//  250 ms default; inject .zero in unit tests). F2-02 creates an EventsStore
//  via @State; it does not live in the app-wide environment.
//
//  No Supabase SDK import — data access goes through the EventsReader protocol.
//

import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "EventsStore")

// MARK: - EventsStore

@MainActor
@Observable
final class EventsStore {

    // MARK: - Observed state

    private(set) var results: [Event] = []
    private(set) var isLoading = false
    private(set) var lastError: String?

    // MARK: - Private

    private let reader: any EventsReader
    private let debounceDuration: Duration
    private static let defaultLimit = 50
    /// Fetches real shows when a search is thin (nil in tests and previews).
    private let importer: (any EventImporting)?
    /// A search with fewer results than this asks the importer for more.
    static let importThreshold = 5
    /// Searches already sent to the importer this session (lowercased), so each goes once.
    @ObservationIgnored private var importedQueries: Set<String> = []
    /// The query the visible results belong to.
    @ObservationIgnored private var currentQuery = ""

    /// The in-flight search task. Cancelled and replaced on each new non-empty query.
    // nonisolated(unsafe): Task<Void,Never> is Sendable; cancel() is safe from deinit.
    @ObservationIgnored nonisolated(unsafe) private var activeTask: Task<Void, Never>?

    // MARK: - Init / deinit

    /// - Parameters:
    ///   - reader: Data source. Inject a stub in unit tests.
    ///   - debounceDuration: Delay before calling `reader.search`. Default 250 ms.
    ///     Pass `.zero` in unit tests to skip the sleep.
    ///   - importer: Asked for more shows when a search returns fewer than `importThreshold`.
    ///     Defaults to nil; the app's Search passes `SupabaseEventImporter.live`.
    init(
        reader: any EventsReader = SupabaseEventsReader(client: SupabaseClientProvider.shared),
        debounceDuration: Duration = .milliseconds(250),
        importer: (any EventImporting)? = nil
    ) {
        self.reader = reader
        self.debounceDuration = debounceDuration
        self.importer = importer
    }

    deinit {
        activeTask?.cancel()
    }

    // MARK: - Search

    /// Runs an event search for `query`.
    ///
    /// - Empty or whitespace-only input: clears `results`, `lastError`, `isLoading` and
    ///   returns without touching the network.
    /// - Non-empty input: cancels any in-flight task, sets `isLoading = true`, queries
    ///   the reader, and writes `results`. On error, leaves `results` unchanged so a
    ///   stale list stays visible during a transient failure.
    /// - Last-in-wins: a new call cancels the previous task; the second call's output
    ///   is what `results` holds when both finish.
    func search(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)

        activeTask?.cancel()
        activeTask = nil
        currentQuery = trimmed

        guard !trimmed.isEmpty else {
            results = []
            isLoading = false
            lastError = nil
            return
        }

        isLoading = true

        let duration = debounceDuration
        let task = Task {
            do {
                // Debounce: wait before hitting the network. The cancel at the top of
                // search(_:) interrupts this sleep when a newer call arrives, giving
                // last-in-wins semantics identical to UsernameViewModel's pattern.
                try await Task.sleep(for: duration)
                guard !Task.isCancelled else { return }
                let rows = try await reader.search(query: trimmed, limit: Self.defaultLimit)
                guard !Task.isCancelled else { return }
                results = rows
                lastError = nil
                isLoading = false
            } catch is CancellationError {
                // Cancelled by a newer search call; leave all state unchanged.
            } catch {
                guard !Task.isCancelled else { return }
                logger.error("EventsStore search failed: \(error)")
                lastError = "We couldn't search events. Please try again."
                isLoading = false
            }
        }
        activeTask = task
    }

    /// Called when the user submits the search (Return key), never while typing: each import
    /// spends a Ticketmaster / MusicBrainz call. Waits for the typed search, and if it came back
    /// thin asks the importer once per query, then searches again if it added shows.
    /// Failures are silent: the results already on screen stay.
    func importIfThin(query rawQuery: String) async {
        await awaitSearch()
        let query = rawQuery.trimmingCharacters(in: .whitespaces)
        let key = query.lowercased()
        guard let importer, results.count < Self.importThreshold, query.count >= 3,
              !importedQueries.contains(key) else { return }
        importedQueries.insert(key)
        do {
            let imported = try await importer.importEvents(matching: query)
            guard imported > 0, !Task.isCancelled else { return }
            let rows = try await reader.search(query: query, limit: Self.defaultLimit)
            // The user may have typed on while the import ran; don't replace newer results.
            guard !Task.isCancelled, query == currentQuery else { return }
            results = rows
        } catch {
            if !(error is CancellationError) {
                logger.error("Event import failed: \(error)")
            }
        }
    }

    /// Waits for the in-flight search task to finish. Use in unit tests after `search(query:)`.
    func awaitSearch() async {
        await activeTask?.value
    }
}
