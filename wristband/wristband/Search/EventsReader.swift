//
//  EventsReader.swift
//  wristband
//
//  Protocol seam for event search (F2-01; search_events RPC since the search fix).
//  `SupabaseEventsReader` is the live conformance; inject a stub in unit tests.
//
//  Only this file imports the Supabase SDK within the Search feature; EventsStore
//  imports Observation only.
//

import Foundation
import Supabase

// MARK: - Shared formatters

/// Shared ISO 8601 formatter with internet-datetime options. Reused across all
/// date-range queries so the format matches PostgREST timestamp parsing exactly.
private let iso8601: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f
}()

// MARK: - Errors

/// Errors thrown by `EventsReader` implementations.
enum EventsReaderError: Error {
    /// The Supabase client is not configured (no `Config.xcconfig`).
    case notConfigured
}

// MARK: - Protocol

/// Abstracts PostgREST event queries. Inject a stub in tests.
///
/// Implementations are called with any non-empty query and must not special-case
/// the input; trimming and empty-input handling live in `EventsStore.search`.
protocol EventsReader: Sendable {
    /// Search-as-you-type over name, venue and city (`search_events` RPC): partial
    /// words and typos match, best match first. Caller trims whitespace
    /// and decides what empty input means; implementations may be called
    /// with any non-empty query and must not special-case it.
    func search(query: String, limit: Int) async throws -> [Event]

    /// Returns events that start between `now - within` and `now`, newest
    /// first, capped at `limit`. Implementations must not special-case
    /// zero events; the caller handles the empty state.
    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event]
}

// MARK: - Supabase implementation

/// Live `EventsReader` backed by Supabase PostgREST.
///
/// When `client` is `nil` (no `Config.xcconfig`) all calls throw
/// `EventsReaderError.notConfigured` without touching the network.
struct SupabaseEventsReader: EventsReader {

    private let client: SupabaseClient?

    nonisolated init(client: SupabaseClient?) {
        self.client = client
    }

    func search(query: String, limit: Int) async throws -> [Event] {
        guard let client else { throw EventsReaderError.notConfigured }
        struct Params: Encodable {
            let q: String
            let max_results: Int
        }
        // Ranking (prefix, then word, then contains, then typo similarity) lives in SQL.
        return try await client
            .rpc("search_events", params: Params(q: query, max_results: limit))
            .select(Event.selectColumns)
            .execute()
            .value
    }

    func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] {
        guard let client else { throw EventsReaderError.notConfigured }
        let from = now.addingTimeInterval(-Double(within.components.seconds))
        return try await client
            .from("events")
            .select(Event.selectColumns)
            .neq("source", value: "user") // Shows people added turn up when you search, never as a suggestion.
            .gte("starts_at", value: iso8601.string(from: from))
            .lte("starts_at", value: iso8601.string(from: now))
            .order("starts_at", ascending: false, nullsFirst: true) // Match events_starts_at_idx (DESC NULLS FIRST).
            .limit(limit)
            .execute()
            .value
    }
}
