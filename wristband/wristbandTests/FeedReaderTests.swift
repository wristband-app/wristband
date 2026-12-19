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
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.visibleFeed(offset: 0, limit: 50) }
    }

    @Test func myWristbandCountThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.myWristbandCount() }
    }
}
