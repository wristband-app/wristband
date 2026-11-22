//
//  UsernameChecker.swift
//  wristband
//
//  Protocol seam for username availability checks and profile updates (F1-04).
//  The concrete `SupabaseUsernameChecker` runs against `public.profiles` using
//  the existing RLS policies:
//    - SELECT authenticated using (true)   → availability probe
//    - UPDATE self using/with-check (id = auth.uid())  → username save
//  No new migration required (spec §Supabase).
//
//  Inject a stub conformance in unit tests to avoid any network calls.
//

import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "UsernameChecker")

// MARK: - Errors

/// Errors thrown by `UsernameChecker` implementations.
enum UsernameCheckerError: Error {
    /// A unique-constraint violation (PostgreSQL 23505) — someone took the name
    /// between the availability check and the save attempt.
    case uniqueViolation
    /// The Supabase client is not configured (no `Config.xcconfig`).
    case notConfigured
    /// The user's session is unavailable at save time.
    case notSignedIn
}

// MARK: - Protocol

/// Abstracts the two Supabase calls made by `UsernameViewModel`: an availability
/// probe (SELECT) and a profile update (PATCH). Inject a fake in tests.
protocol UsernameChecker: Sendable {
    /// Returns `true` when `username` is already taken by another profile.
    func isTaken(_ username: String) async throws -> Bool
    /// Updates the current user's `profiles.username` to `username`.
    /// - Throws `UsernameCheckerError.uniqueViolation` on a 23505 race.
    func save(_ username: String) async throws
}

// MARK: - Supabase implementation

/// Live `UsernameChecker` backed by Supabase PostgREST.
///
/// The Supabase client carries the authenticated session, so the user ID is
/// read from `client.auth.currentUser` at save time — no need to pass it at
/// construction. When `client` is `nil` (no config) all calls fail gracefully.
struct SupabaseUsernameChecker: UsernameChecker {

    private let client: SupabaseClient?

    /// Minimal row for the availability probe: only the `id` column.
    private struct ProfileIdRow: Decodable {
        let id: UUID
    }

    init(client: SupabaseClient?) {
        self.client = client
    }

    // MARK: - Availability check

    func isTaken(_ username: String) async throws -> Bool {
        guard let client else { throw UsernameCheckerError.notConfigured }
        let rows: [ProfileIdRow] = try await client
            .from("profiles")
            .select("id")
            .eq("username", value: username)
            .limit(1)
            .execute()
            .value
        return !rows.isEmpty
    }

    // MARK: - Save

    func save(_ username: String) async throws {
        guard let client else { throw UsernameCheckerError.notConfigured }
        guard let userId = client.auth.currentUser?.id else {
            throw UsernameCheckerError.notSignedIn
        }
        do {
            try await client
                .from("profiles")
                .update(["username": username])
                .eq("id", value: userId.uuidString)
                .execute()
        } catch let e as PostgrestError where e.code == "23505" {
            throw UsernameCheckerError.uniqueViolation
        } catch let e as PostgrestError where e.code == "23514" && e.message.contains("objectionable_content") {
            // The content filter (20261121130000_blocks_reports.sql) rejected the name. Shown like a
            // taken name: the user gets the suggestions and picks another, without detail on why.
            throw UsernameCheckerError.uniqueViolation
        }
        // Other errors propagate as-is.
    }
}
