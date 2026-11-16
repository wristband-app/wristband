//
//  EventsSearchLiveTests.swift
//  wristbandTests
//
//  Live-skippable integration test for SupabaseEventsReader.search (F2-01).
//  Requires a local Supabase instance with the seed applied and the
//  20261116120000_events_search_tsvector.sql migration in place, plus a
//  resolved Config.xcconfig.
//
//  Skips automatically on CI and on dev machines that have not set up
//  Config.xcconfig. Never prints the URL or key in test output.
//

import Foundation
import Testing
import Supabase
@testable import wristband

@MainActor
@Suite("Events search (live)")
struct EventsSearchLiveTests {

    /// True when the app bundle carries a resolved (non-empty, non-substitution) config.
    /// `nonisolated` so it can be evaluated inside the `@Sendable` `.enabled(if:)` closure.
    nonisolated static var isConfigured: Bool {
        (try? SupabaseConfig.resolveFromBundle()) != nil
    }

    @Test(
        "search('Crimson') returns at least one row containing 'Crimson'",
        .enabled(if: isConfigured)
    )
    func searchCrimsonReturnsAtLeastOneRow() async throws {
        let client = try #require(SupabaseClientProvider.shared)
        let reader = SupabaseEventsReader(client: client)

        let results = try await reader.search(query: "Crimson", limit: 10)

        #expect(!results.isEmpty, "Expected at least one row for 'Crimson'; check that the seed and migration are applied.")

        let hasCrimson = results.contains { event in
            event.name.localizedCaseInsensitiveContains("Crimson") ||
            event.venueName.localizedCaseInsensitiveContains("Crimson")
        }
        #expect(hasCrimson, "At least one result must contain 'Crimson' in name or venueName.")
    }
}
