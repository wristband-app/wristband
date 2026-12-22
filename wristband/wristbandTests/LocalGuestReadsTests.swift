//
//  LocalGuestReadsTests.swift
//  wristbandTests
//
//  Local guest walkthrough: no client is not a guest read; a missing session
//  with a configured client is.
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("Local guest reads")
struct LocalGuestReadsTests {

    @Test("A missing client is not a local guest read")
    func nilClientIsInactive() {
        #expect(LocalGuestReads.isActive(nil) == false)
    }

    @Test("Feed, profile and activity readers still throw when there is no client")
    func nilClientStillThrows() async {
        let feed = SupabaseFeedReader(client: nil)
        await #expect(throws: FeedReaderError.notConfigured) { try await feed.visibleFeed(after: nil, limit: 10) }
        let profile = SupabaseProfileReader(client: nil)
        await #expect(throws: ProfileReaderError.notConfigured) { try await profile.myProfile() }
        let activity = SupabaseActivityReader(client: nil)
        await #expect(throws: ActivityReaderError.notConfigured) { try await activity.unreadCount() }
    }
}
