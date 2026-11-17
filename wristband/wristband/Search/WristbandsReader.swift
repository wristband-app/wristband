//
//  WristbandsReader.swift
//  wristband
//
//  Protocol seam for checking which events the signed-in user has already logged (F2-02).
//  `SupabaseWristbandsReader` is the live conformance backed by `public.wristbands`.
//  The SELECT policy (wristbands select visible, user_id = auth.uid() branch) scopes
//  results to the current user's own rows — no new RLS policy required.
//
//  Only this file imports the Supabase SDK for the wristbands seam; callers import
//  Foundation only.
//

import Foundation
import Supabase

// MARK: - Protocol

/// Abstracts the lookup that checks which events the current user has already logged.
///
/// Inject a stub in tests. Live conformance queries `public.wristbands` with
/// `.in("event_id", values:)` and relies on the existing RLS policy to filter to
/// the authenticated user's own rows.
protocol WristbandsReader: Sendable {
    /// Returns the subset of `eventIDs` the current user has already logged.
    /// Caller passes the recent events it just fetched.
    func loggedEventIDs(in eventIDs: [UUID]) async throws -> Set<UUID>
}

// MARK: - Errors

/// Errors thrown by `WristbandsReader` implementations.
enum WristbandsReaderError: Error {
    /// The Supabase client is not configured (no `Config.xcconfig`).
    case notConfigured
}

// MARK: - Supabase implementation

/// Live `WristbandsReader` backed by Supabase PostgREST.
///
/// When `client` is `nil` (no `Config.xcconfig`) all calls throw
/// `WristbandsReaderError.notConfigured` without touching the network.
struct SupabaseWristbandsReader: WristbandsReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func loggedEventIDs(in eventIDs: [UUID]) async throws -> Set<UUID> {
        guard let client else { throw WristbandsReaderError.notConfigured }
        guard !eventIDs.isEmpty else { return [] }

        // Decoded only to extract the event_id; not exposed beyond this function.
        struct Row: Decodable { let event_id: UUID }

        let rows: [Row] = try await client
            .from("wristbands")
            .select("event_id")
            .in("event_id", values: eventIDs.map(\.uuidString))
            .execute()
            .value
        return Set(rows.map(\.event_id))
    }
}
