//
//  FeedReaderTests.swift
//  wristbandTests
//
//  F7-02: with no Supabase client every read throws `.notConfigured`.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("SupabaseFeedReader")
struct FeedReaderTests {

    private let reader = SupabaseFeedReader(client: nil)

    @Test func visibleFeedThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.visibleFeed(after: nil, limit: 50) }
    }

    @Test func cursorUsesExactTimestampAndStrictDescendingIDTieBreak() {
        let timestamp = "2026-12-19T12:00:00.123456+00:00"
        let id = UUID()
        let cursor = FeedCursor(timestamp: timestamp, id: id)
        #expect(cursor.olderRowsFilter ==
            "created_at.lt.\"2026-12-19T12:00:00.123456+00:00\",and(created_at.eq.\"2026-12-19T12:00:00.123456+00:00\",id.lt.\(id.uuidString))")
    }

    @Test func myWristbandCountThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.myWristbandCount() }
    }
}
