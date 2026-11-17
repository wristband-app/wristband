//
//  EventRequestWriter.swift
//  wristband
//
//  Protocol seam for inserting a user-submitted show request (F2-04).
//  `SupabaseEventRequestWriter` is the live conformance; inject a stub in tests.
//
//  Only this file imports the Supabase SDK within the Search feature for writes;
//  mirrors the seam pattern used by EventsReader and WristbandsReader.
//

import Foundation
import Supabase

// MARK: - Protocol

/// Abstracts the event-request insert. Inject a stub in unit tests.
///
/// Implementations receive the trimmed query (or `nil` for the B02 CantFindCard
/// path) and must not perform additional trimming.
protocol EventRequestWriter: Sendable {
    /// Submits a show request with an optional search query.
    /// - Parameter query: The user's trimmed search text, or `nil` for the
    ///   B02 CantFindCard path (no search term entered).
    func create(query: String?) async throws
}

// MARK: - Errors

/// Errors thrown by `EventRequestWriter` implementations.
enum EventRequestWriterError: Error {
    /// The Supabase client is not configured (no `Config.xcconfig`) or the
    /// user has no active session.
    case notConfigured
}

// MARK: - Supabase implementation

/// Live `EventRequestWriter` backed by Supabase PostgREST.
///
/// When `client` is `nil` (no `Config.xcconfig`) all calls throw
/// `EventRequestWriterError.notConfigured` without touching the network.
struct SupabaseEventRequestWriter: EventRequestWriter {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func create(query: String?) async throws {
        guard let client else { throw EventRequestWriterError.notConfigured }
        // Payload: user_id is validated on the server via the RLS policy's
        // with check; we still send it explicitly so PostgREST accepts the insert.
        struct Insert: Encodable {
            let user_id: UUID
            let query: String?
        }
        guard let user = client.auth.currentUser else {
            throw EventRequestWriterError.notConfigured
        }
        _ = try await client
            .from("event_requests")
            .insert(Insert(user_id: user.id, query: query))
            .execute()
    }
}
