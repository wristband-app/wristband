//
//  EventsReader.swift
//  wristband
//
//  Protocol seam for full-text event search (F2-01).
//  `SupabaseEventsReader` is the live conformance; inject a stub in unit tests.
//
//  Only this file imports the Supabase SDK within the Search feature; EventsStore
//  imports Observation only.
//

import Foundation
import Supabase

// MARK: - Errors

/// Errors thrown by `EventsReader` implementations.
enum EventsReaderError: Error {
    /// The Supabase client is not configured (no `Config.xcconfig`).
    case notConfigured
}

// MARK: - Protocol

/// Abstracts the PostgREST full-text search call. Inject a stub in tests.
///
/// Implementations are called with any non-empty query and must not special-case
/// the input; trimming and empty-input handling live in `EventsStore.search`.
protocol EventsReader: Sendable {
    /// Full-text search over name + venue_name using websearch_to_tsquery.
    /// Returns rows ordered by starts_at descending. Caller trims whitespace
    /// and decides what empty input means; implementations may be called
    /// with any non-empty query and must not special-case it.
    func search(query: String, limit: Int) async throws -> [Event]
}

// MARK: - Supabase implementation

/// Live `EventsReader` backed by Supabase PostgREST.
///
/// When `client` is `nil` (no `Config.xcconfig`) all calls throw
/// `EventsReaderError.notConfigured` without touching the network.
struct SupabaseEventsReader: EventsReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func search(query: String, limit: Int) async throws -> [Event] {
        guard let client else { throw EventsReaderError.notConfigured }
        return try await client
            .from("events")
            .select("id,name,venue_name,venue_city,starts_at,year,source,source_id")
            .textSearch("search", query: query, type: .websearch)
            .order("starts_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }
}
