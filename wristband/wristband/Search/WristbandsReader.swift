//
//  WristbandsReader.swift
//  wristband
//
//  Protocol seam for checking which events the signed-in user has already logged (F2-02).
//  `SupabaseWristbandsReader` is the live conformance backed by `public.wristbands`.
//  Filters by the signed-in user's id explicitly: the wristbands SELECT policy also
//  returns public and followed users' rows, so RLS alone would mark shows other
//  people logged.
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
/// `.in("event_id", values:)` filtered to the signed-in user's `user_id`.
protocol WristbandsReader: Sendable {
    /// The score the current user gave each of `eventIDs` they have logged; nil for a show logged
    /// without one. A show that isn't a key isn't logged.
    func loggedScores(in eventIDs: [UUID]) async throws -> [UUID: Int?]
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

    nonisolated init(client: SupabaseClient?) {
        self.client = client
    }

    func loggedScores(in eventIDs: [UUID]) async throws -> [UUID: Int?] {
        guard let client else { throw WristbandsReaderError.notConfigured }
        // Signed out has logged nothing: return nothing rather than throw (which would surface as lastError).
        guard !eventIDs.isEmpty, let userID = client.auth.currentUser?.id else { return [:] }

        struct Row: Decodable { let event_id: UUID; let score: Int? }

        let rows: [Row] = try await client
            .from("wristbands")
            .select("event_id, score")
            .eq("user_id", value: userID.uuidString)
            .in("event_id", values: eventIDs.map(\.uuidString))
            .execute()
            .value
        return Dictionary(rows.map { ($0.event_id, $0.score) }, uniquingKeysWith: { first, _ in first })
    }
}
