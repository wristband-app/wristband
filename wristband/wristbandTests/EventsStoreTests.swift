//
//  EventsStoreTests.swift
//  wristbandTests
//
//  State-machine tests for EventsStore (F2-01).
//  Uses StubEventsReader — no network calls; no Supabase SDK import.
//  Mirrors UsernameViewModelTests structure: stub in-file, @MainActor suite.
//  Spec: .pipeline/f2-event-seed-and-model/spec.md § Testing Strategy
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stub

/// In-memory EventsReader for unit tests. Configurable return values and errors.
final class StubEventsReader: EventsReader, @unchecked Sendable {
    /// Rows returned by `search`. Replaced between tests.
    var stubbedResults: [Event] = []
    /// When non-nil, `search` throws this error instead of returning results.
    var stubbedError: Error?
    /// Number of `search` calls received.
    private(set) var searchCallCount = 0
    /// Queries passed to `search`, in order.
    private(set) var receivedQueries: [String] = []

    func search(query: String, limit: Int) async throws -> [Event] {
        searchCallCount += 1
        receivedQueries.append(query)
        if let error = stubbedError { throw error }
        return stubbedResults
    }

    // MARK: - recent (F2-02)

    /// Rows returned by `recent`. Replaced between tests.
    var stubbedRecent: [Event] = []
    /// When non-nil, `recent` throws this error instead of returning results.
    var stubbedRecentError: Error?
    /// Number of `recent` calls received.
    private(set) var recentCallCount = 0
    /// Arguments passed to `recent`, in order.
    private(set) var recentInvocations: [(limit: Int, within: Duration, now: Date)] = []

    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] {
        recentCallCount += 1
        recentInvocations.append((limit: limit, within: within, now: now))
        if let error = stubbedRecentError { throw error }
        return stubbedRecent
    }
}

// MARK: - Helpers

/// Minimal Event factory for tests; avoids repeating all fields.
nonisolated private func makeSampleEvent(
    id: UUID = UUID(),
    name: String = "Test Event",
    venueName: String = "Test Venue",
    venueCity: String? = nil,
    startsAt: Date = Date(timeIntervalSince1970: 1_743_811_200),
    year: Int = 2025,
    source: String = "test",
    sourceId: String = "test-1"
) -> Event {
    Event(
        id: id,
        name: name,
        venueName: venueName,
        venueCity: venueCity,
        startsAt: startsAt,
        year: year,
        source: source,
        sourceId: sourceId
    )
}

// MARK: - Suite

@MainActor
@Suite("EventsStore")
struct EventsStoreTests {

    // MARK: - Empty / whitespace query

    @Test("empty query clears results without calling reader")
    func emptyQueryClearsResultsWithoutCallingReader() async {
        let stub = StubEventsReader()
        let store = EventsStore(reader: stub, debounceDuration: .zero)

        await store.search(query: "")

        #expect(store.results.isEmpty)
        #expect(store.isLoading == false)
        #expect(store.lastError == nil)
        #expect(stub.searchCallCount == 0, "Reader must not be called for an empty query")
    }

    @Test("whitespace-only query behaves the same as empty")
    func whitespaceOnlyQueryBehavesLikeEmpty() async {
        let stub = StubEventsReader()
        let store = EventsStore(reader: stub, debounceDuration: .zero)

        await store.search(query: "   ")

        #expect(store.results.isEmpty)
        #expect(store.isLoading == false)
        #expect(store.lastError == nil)
        #expect(stub.searchCallCount == 0)
    }

    // MARK: - Happy path

    @Test("non-empty query writes results, flips isLoading, clears lastError")
    func nonEmptyQueryWritesResults() async {
        let stub = StubEventsReader()
        stub.stubbedResults = [
            makeSampleEvent(id: UUID(), name: "Alpha"),
            makeSampleEvent(id: UUID(), name: "Beta")
        ]
        let store = EventsStore(reader: stub, debounceDuration: .zero)

        await store.search(query: "alpha")
        await store.awaitSearch()

        #expect(store.results.count == 2)
        #expect(store.results[0].name == "Alpha")
        #expect(store.results[1].name == "Beta")
        #expect(store.isLoading == false)
        #expect(store.lastError == nil)
    }

    @Test("non-empty query passes trimmed text to reader")
    func nonEmptyQueryPassesTrimmedTextToReader() async {
        let stub = StubEventsReader()
        stub.stubbedResults = [makeSampleEvent()]
        let store = EventsStore(reader: stub, debounceDuration: .zero)

        await store.search(query: "  velvet  ")
        await store.awaitSearch()

        #expect(stub.receivedQueries.first == "velvet")
    }

    // MARK: - Error path

    @Test("reader error leaves results unchanged and sets friendly lastError")
    func readerErrorLeavesResultsUnchanged() async {
        struct TestError: Error {}
        let stub = StubEventsReader()

        // Seed the store with one successful result first.
        let previousResult = makeSampleEvent(name: "Previous Result")
        stub.stubbedResults = [previousResult]
        let store = EventsStore(reader: stub, debounceDuration: .zero)
        await store.search(query: "first")
        await store.awaitSearch()
        #expect(store.results.count == 1, "Pre-condition: first search succeeded")

        // Now throw on the second search.
        stub.stubbedError = TestError()
        await store.search(query: "second")
        await store.awaitSearch()

        #expect(store.results.count == 1, "results must be unchanged after an error")
        #expect(store.results.first?.name == "Previous Result")
        #expect(store.lastError == "We couldn't search events. Please try again.")
        #expect(store.isLoading == false)
    }

    // MARK: - Last-in-wins

    @Test("second search cancels first; results match the second call's output")
    func secondSearchCancelsFirst() async {
        // Reader that hangs for the "first" query and returns quickly for "second".
        // This is robust to debounce: whether Task A is cancelled before or after it
        // enters the reader, Task B always calls reader("second") which returns quickly.
        let reader = ClosureEventsReader { query, _ in
            if query == "first" {
                // Hang until cancelled (or until the 60s timeout).
                try await Task.sleep(for: .seconds(60))
                return []
            }
            return [makeSampleEvent(name: "Second")]
        }

        // .zero debounce so test completes quickly.
        let store = EventsStore(reader: reader, debounceDuration: .zero)

        // Start first search; yield so Task A's debounce sleep + cancellation-check
        // runs before we cancel it via the second search.
        await store.search(query: "first")
        await Task.yield()

        // Second search cancels the first.
        await store.search(query: "second")
        await store.awaitSearch()

        #expect(store.results.count == 1)
        #expect(store.results.first?.name == "Second")
        #expect(store.isLoading == false)
    }

    // MARK: - Debounce (F2-03)

    @Test("two rapid calls within the debounce window run the reader only once")
    func twoRapidCallsWithinDebounceWindowRunReaderOnce() async {
        let stub = StubEventsReader()
        stub.stubbedResults = [makeSampleEvent(name: "Result")]
        // 100ms window so the test completes quickly but we can still issue two calls
        // before the sleep expires.
        let store = EventsStore(reader: stub, debounceDuration: .milliseconds(100))

        // Fire both calls back-to-back before the first task's sleep completes.
        await store.search(query: "alp")
        await store.search(query: "alph")   // cancels "alp"'s sleeping task

        // Wait for the second (surviving) task to finish.
        await store.awaitSearch()

        #expect(stub.searchCallCount == 1, "reader called once after debounce coalescing")
        #expect(stub.receivedQueries == ["alph"], "reader receives only the final query")
    }

    @Test("debounce of zero behaves like a direct call")
    func debounceOfZeroBehavesLikeDirectCall() async {
        let stub = StubEventsReader()
        stub.stubbedResults = [makeSampleEvent(name: "Direct")]
        let store = EventsStore(reader: stub, debounceDuration: .zero)

        await store.search(query: "direct")
        await store.awaitSearch()

        #expect(stub.searchCallCount == 1)
        #expect(store.results.first?.name == "Direct")
        #expect(store.isLoading == false)
    }

    // MARK: - notConfigured reader

    @Test("SupabaseEventsReader(client: nil) throws notConfigured")
    func nilClientThrowsNotConfigured() async throws {
        let reader = SupabaseEventsReader(client: nil)
        await #expect(throws: EventsReaderError.notConfigured) {
            _ = try await reader.search(query: "test", limit: 10)
        }
    }
}

// MARK: - ClosureEventsReader (test helper)

/// An EventsReader that delegates to a closure. Lets individual tests inject
/// arbitrary async behaviour without subclassing or introducing extra types.
private struct ClosureEventsReader: EventsReader {
    let body: @Sendable (String, Int) async throws -> [Event]

    func search(query: String, limit: Int) async throws -> [Event] {
        try await body(query, limit)
    }

    // `recent` is not exercised by the last-in-wins test; return empty.
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] { [] }
}
