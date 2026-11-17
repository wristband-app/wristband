//
//  EventScoreReader.swift
//  wristband
//
//  Protocol seam for the event_score RPC (F3-01).
//  `SupabaseEventScoreReader` is the live conformance; inject a stub in tests.
//
//  Only this file imports the Supabase SDK within the Event feature for reads.
//

import Foundation
import Supabase
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "EventScoreReader")

// MARK: - Protocol

/// Fetches the aggregate score, rating count, and 11-bucket histogram for an event.
///
/// The underlying function is SECURITY DEFINER so the aggregate counts all wristbands
/// regardless of visibility — not just the ones the viewer can see via RLS.
protocol EventScoreReader: Sendable {
    func score(for eventID: UUID) async throws -> EventScore
}

// MARK: - Errors

enum EventScoreReaderError: Error {
    /// The Supabase client is not configured (no `Config.xcconfig`) or the
    /// user has no active session.
    case notConfigured
}

// MARK: - Supabase implementation

/// Live `EventScoreReader` backed by the `event_score(uuid)` RPC.
///
/// When `client` is `nil` (no `Config.xcconfig`) all calls throw
/// `EventScoreReaderError.notConfigured` without touching the network.
struct SupabaseEventScoreReader: EventScoreReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func score(for eventID: UUID) async throws -> EventScore {
        guard let client else { throw EventScoreReaderError.notConfigured }

        struct Params: Encodable {
            let p_event_id: UUID
        }

        let rows: [EventScoreRow] = try await client
            .rpc("event_score", params: Params(p_event_id: eventID))
            .execute()
            .value

        guard let first = rows.first else {
            // The function always returns one row (coalesce ensures non-null), but guard
            // defensively; return a zero-count score if the array is somehow empty.
            return EventScore(avg: 0, count: 0, buckets: Array(repeating: 0, count: 11))
        }
        return first.eventScore
    }
}
