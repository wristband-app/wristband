//
//  SavedEventsClient.swift
//  wristband
//
//  Protocol seam for the saved_events bookmark toggle (F3-01).
//  `SupabaseSavedEventsClient` is the live conformance; inject a stub in tests.
//
//  Only this file imports the Supabase SDK within the Event feature for this write.
//

import Foundation
import Supabase

// MARK: - Protocol

/// Checks and toggles the current user's saved-event bookmark for a given event.
protocol SavedEventsClient: Sendable {
    /// Returns `true` when the current user has a saved row for `eventID`.
    func isSaved(eventID: UUID) async throws -> Bool
    /// Upserts (saved=true) or deletes (saved=false) the saved row for `eventID`.
    func setSaved(eventID: UUID, saved: Bool) async throws
}

// MARK: - Errors

enum SavedEventsClientError: Error {
    /// The Supabase client is not configured or there is no active session.
    case notConfigured
}

// MARK: - Supabase implementation

/// Live `SavedEventsClient` backed by PostgREST reads/writes on `saved_events`.
///
/// - `isSaved`: selects one row; non-empty → true.
/// - `setSaved(saved: true)`: upserts (onConflict: user_id, event_id) so a double-tap
///   is idempotent and does not error.
/// - `setSaved(saved: false)`: deletes the row; a delete on a missing row is a 204 no-op.
struct SupabaseSavedEventsClient: SavedEventsClient {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func isSaved(eventID: UUID) async throws -> Bool {
        guard let client else { throw SavedEventsClientError.notConfigured }
        guard let uid = client.auth.currentUser?.id else {
            throw SavedEventsClientError.notConfigured
        }

        struct Row: Decodable {
            let event_id: UUID
        }

        let rows: [Row] = try await client
            .from("saved_events")
            .select("event_id")
            .eq("user_id", value: uid.uuidString)
            .eq("event_id", value: eventID.uuidString)
            .limit(1)
            .execute()
            .value

        return !rows.isEmpty
    }

    func setSaved(eventID: UUID, saved: Bool) async throws {
        guard let client else { throw SavedEventsClientError.notConfigured }
        guard let uid = client.auth.currentUser?.id else {
            throw SavedEventsClientError.notConfigured
        }

        if saved {
            struct Row: Encodable {
                let user_id: UUID
                let event_id: UUID
            }
            _ = try await client
                .from("saved_events")
                .upsert(Row(user_id: uid, event_id: eventID))
                .execute()
        } else {
            _ = try await client
                .from("saved_events")
                .delete()
                .eq("user_id", value: uid.uuidString)
                .eq("event_id", value: eventID.uuidString)
                .execute()
        }
    }
}
