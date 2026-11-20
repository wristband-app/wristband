//
//  FollowsClientTests.swift
//  wristbandTests
//

import Foundation
import Testing
@testable import wristband

@MainActor @Suite("SupabaseFollowsClient")
struct FollowsClientTests {

    private let client = SupabaseFollowsClient(client: nil)

    @Test func graphThrowsNotConfigured() async {
        await #expect(throws: FollowsError.notConfigured) { try await client.myFollowGraph() }
    }

    @Test func followThrowsNotConfigured() async {
        await #expect(throws: FollowsError.notConfigured) {
            try await client.setFollowing(UUID(), true)
        }
    }

    @Test func unfollowThrowsNotConfigured() async {
        await #expect(throws: FollowsError.notConfigured) {
            try await client.setFollowing(UUID(), false)
        }
    }
}
