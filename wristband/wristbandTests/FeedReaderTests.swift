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

    @Test func friendsFeedThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.friendsFeed(limit: 50) }
    }

    @Test func myWristbandCountThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.myWristbandCount() }
    }

    @Test func thisWeekThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) {
            try await reader.thisWeek(from: Date(), days: 7, limit: 10, city: nil)
        }
    }
}
