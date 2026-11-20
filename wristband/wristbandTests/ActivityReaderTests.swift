//
//  ActivityReaderTests.swift
//  wristbandTests
//
//  F7-04: with no Supabase client every call throws `.notConfigured`.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("SupabaseActivityReader")
struct ActivityReaderTests {

    private let reader = SupabaseActivityReader(client: nil)

    @Test func recentThrowsNotConfigured() async {
        await #expect(throws: ActivityReaderError.notConfigured) { try await reader.recent(limit: 100) }
    }

    @Test func unreadCountThrowsNotConfigured() async {
        await #expect(throws: ActivityReaderError.notConfigured) { try await reader.unreadCount() }
    }

    @Test func markReadThrowsNotConfigured() async {
        await #expect(throws: ActivityReaderError.notConfigured) {
            try await reader.markRead(ids: [UUID()], olderThan: nil)
        }
    }
}
