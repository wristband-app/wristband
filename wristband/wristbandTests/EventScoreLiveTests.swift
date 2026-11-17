//
//  EventScoreLiveTests.swift
//  wristbandTests
//
//  Live integration test for the event_score RPC (F3-01).
//  Requires the hosted Supabase schema with 20261118120000_event_score.sql applied
//  and the app bundle to carry resolved SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY.
//
//  Skips automatically when:
//    • Config.xcconfig is not set up (SupabaseClientProvider.shared is nil), OR
//    • The user has no authenticated session (the RPC requires `authenticated` role).
//
//  The function always returns exactly one row; the test verifies that the row
//  decodes without error and that count + buckets have the expected shape.
//

import Foundation
import Testing
import Supabase
@testable import wristband

@MainActor
@Suite("EventScore live RPC")
struct EventScoreLiveTests {

    /// True when the app bundle carries a resolved (non-empty) Supabase config.
    nonisolated static var isConfigured: Bool {
        (try? SupabaseConfig.resolveFromBundle()) != nil
    }

    /// Call the RPC with a random UUID so there are no matching wristbands; expect
    /// count == 0 and buckets.count == 11. Skips when not configured.
    @Test("event_score RPC returns well-formed zero-row result for unknown event", .enabled(if: isConfigured))
    func rpcReturnsWellFormedResult() async throws {
        guard let client = SupabaseClientProvider.shared else {
            return // No config — skip gracefully
        }

        // Sign in anonymously so we have an `authenticated` role session.
        // If this throws (e.g. anon sign-in disabled), the test is skipped below.
        do {
            try await client.auth.signInAnonymously()
        } catch {
            // Some hosted projects disable anon sign-in; skip gracefully.
            return
        }

        defer {
            // Best-effort sign-out; ignore errors.
            Task { try? await client.auth.signOut() }
        }

        struct Params: Encodable {
            let p_event_id: UUID
        }

        let params = Params(p_event_id: UUID()) // Random UUID — no wristbands expected.
        let rows: [EventScoreRow] = try await client
            .rpc("event_score", params: params)
            .execute()
            .value

        // The SECURITY DEFINER function always returns exactly one row via COALESCE.
        #expect(rows.count == 1)
        guard let row = rows.first else { return }
        // No wristbands for a random event → count should be zero.
        #expect(row.count == 0)
        // Buckets array must always have exactly 11 elements (scores 0–10).
        #expect(row.buckets.count == 11)
    }
}
