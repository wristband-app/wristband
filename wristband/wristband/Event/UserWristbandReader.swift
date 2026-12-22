//
//  UserWristbandReader.swift
//  wristband
//
//  Protocol seam for reading the current user's own wristband for an event (F4-02).
//  Used to pre-fill the Log sheet on re-open. `SupabaseUserWristbandReader` is
//  the live conformance; inject a stub in tests.
//

import Foundation
import Supabase

// MARK: - Protocol

/// Returns the current user's wristband row for a given event, or nil if none exists.
protocol UserWristbandReader: Sendable {
    /// Returns the user's own wristband for `eventID`, or `nil` if none.
    func myWristband(for eventID: UUID) async throws -> ExistingWristband?
}

// MARK: - Errors

/// Errors thrown by `UserWristbandReader` implementations.
enum UserWristbandReaderError: Error, Equatable {
    /// The Supabase client is not configured or there is no active session.
    case notConfigured
}

// MARK: - Supabase implementation

/// Live `UserWristbandReader` backed by a PostgREST SELECT on `wristbands`.
///
/// Selects only the prefill columns (score, note, visibility, serial). The user_id
/// filter is enforced both by the RLS policy and by the explicit eq clause.
///
/// When `client` is `nil` all calls throw `UserWristbandReaderError.notConfigured`.
struct SupabaseUserWristbandReader: UserWristbandReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func myWristband(for eventID: UUID) async throws -> ExistingWristband? {
        guard let client else { throw UserWristbandReaderError.notConfigured }
        guard let userID = client.auth.currentUser?.id else {
            throw UserWristbandReaderError.notConfigured
        }

        struct Row: Decodable {
            let score: Int?
            let note: String?
            let visibility: String
            let serial: Int?
            let id: UUID
        }

        let rows: [Row] = try await client
            .from("wristbands")
            .select("id,score,note,visibility,serial")
            .eq("user_id", value: userID.uuidString)
            .eq("event_id", value: eventID.uuidString)
            .limit(1)
            .execute()
            .value

        guard let row = rows.first else { return nil }
        return ExistingWristband(
            score: row.score,
            note: row.note,
            visibility: row.visibility,
            serial: row.serial,
            id: row.id
        )
    }
}
