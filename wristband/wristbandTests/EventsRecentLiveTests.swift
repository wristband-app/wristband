//
//  EventsRecentLiveTests.swift
//  wristbandTests
//
//  Live-skippable integration test for SupabaseEventsReader.recent (F2-02).
//  Requires a local Supabase instance with the seed applied and
//  Config.xcconfig resolved. Skips automatically on CI and unconfigured machines.
//

import Foundation
import Testing
import Supabase
@testable import wristband

@MainActor
@Suite("Events recent (live)")
struct EventsRecentLiveTests {

    nonisolated static var isConfigured: Bool {
        (try? SupabaseConfig.resolveFromBundle()) != nil
    }

    @Test(
        "recent returns at most `limit` rows and they are ordered newest-first",
        .enabled(if: isConfigured)
    )
    func recent_returnsAtMostLimitRows_newestFirst() async throws {
        let client = try #require(SupabaseClientProvider.shared)
        let reader = SupabaseEventsReader(client: client)

        // Two-year window to exercise a seeded database regardless of the current clock.
        let results = try await reader.recent(
            limit: 3,
            within: .seconds(60 * 60 * 24 * 365 * 2),
            now: Date()
        )

        #expect(results.count <= 3, "Must not exceed the requested limit")

        // Verify newest-first ordering.
        let dates = results.map(\.startsAt)
        for i in 0..<max(0, dates.count - 1) {
            #expect(dates[i] >= dates[i + 1], "Events must be ordered newest first")
        }
    }
}
