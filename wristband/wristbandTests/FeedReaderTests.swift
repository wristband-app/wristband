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
        let cursor = FeedCursor(timestamp: timestamp, id: .community(id))
        #expect(cursor.olderRowsFilter ==
            "created_at.lt.\"2026-12-19T12:00:00.123456+00:00\",and(created_at.eq.\"2026-12-19T12:00:00.123456+00:00\",id.lt.\(id.uuidString))")
    }

    @Test func mixedPageKeepsDistinctIdentitiesAndTheExactArtistCursor() throws {
        let id = UUID()
        let timestamp = "2026-12-19T12:00:00.123456+00:00"
        let event = Event.placeholder(id: id)
        let photos = [2, 1].map {
            WristbandPhoto(id: UUID(), wristbandID: id, path: "photo-\($0)", position: $0)
        }
        let community = FeedRow(
            id: id, is_artist: nil, created_at: Date(), cursor_time: timestamp, event: event,
            owner: .init(id: UUID(), username: "maya", display_name: nil, avatar_url: nil),
            score: 8, note: "hidden", note_hidden: true, average: nil, photos: photos
        )
        let artist = FeedRow(
            id: id, is_artist: true, created_at: Date(), cursor_time: timestamp, event: event,
            owner: nil, score: nil, note: nil, note_hidden: nil, average: nil, photos: photos
        )
        let page = try FeedPage(rows: [community, artist], limit: 2)
        #expect(page.items.map(\.id) == [.community(id), .artist(id)])
        guard case .community(let log) = page.items.first, case .artist(let show) = page.items.last else {
            Issue.record("Expected both post types")
            return
        }
        #expect(log.note == nil)
        #expect(log.photos.map(\.position) == [1, 2])
        #expect(show.average == nil)
        #expect(show.photos == photos)
        let parameters = FeedParameters(cursor: page.next, limit: 2)
        #expect(parameters.p_artist)
        #expect(parameters.p_id == id)
        #expect(parameters.p_time == timestamp)
        let last = try FeedPage(rows: [community], limit: 2)
        #expect(last.next == nil)
    }

    @Test func myWristbandCountThrowsNotConfigured() async {
        await #expect(throws: FeedReaderError.notConfigured) { try await reader.myWristbandCount() }
    }
}
