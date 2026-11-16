//
//  EventsReadLiveTests.swift
//  wristbandTests
//
//  Live integration test: fetches one row from public.events using the anon key.
//  Requires the hosted Supabase schema (including the anon-read migration) to be applied
//  and the app bundle to carry resolved SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY values.
//
//  Skips automatically on CI and on dev machines that have not set up Config.xcconfig.
//  Never print the URL or key in test output.
//

import Foundation
import Testing
import Supabase
@testable import wristband

@MainActor
@Suite("Events read (live)")
struct EventsReadLiveTests {

    /// True when the app bundle carries a resolved (non-empty, non-substitution) config.
    /// Uses the same resolver as the app so the test runs locally when Config.xcconfig is set up.
    /// `nonisolated` so it can be evaluated inside the `@Sendable` `.enabled(if:)` closure.
    nonisolated static var isConfigured: Bool {
        (try? SupabaseConfig.resolveFromBundle()) != nil
    }

    @Test("fetches the first event row", .enabled(if: isConfigured))
    func fetchesFirstEventRow() async throws {
        let client = try #require(SupabaseClientProvider.shared)
        let response: [EventIDRow] = try await client
            .from("events")
            .select("id")
            .limit(1)
            .execute()
            .value
        #expect(response.count == 1, "Expected 1 row; check that the hosted project has seed data applied.")
    }

    private struct EventIDRow: Decodable {
        let id: UUID
    }
}
