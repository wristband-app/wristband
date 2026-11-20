//
//  FriendProfileReaderTests.swift
//  wristbandTests
//
//  F7-05: FriendProfileReader seam. `StubFriendProfileReader` is shared with the view model tests.
//

import Testing
import Foundation
@testable import wristband

/// In-process `FriendProfileReader`. Settable results and errors, with call counters.
final class StubFriendProfileReader: FriendProfileReader, @unchecked Sendable {
    struct StubError: Error {}

    var profile: Result<FriendHeader?, Error> = .success(FriendFixtures.header)
    var theirs: Result<[ProfileWristband], Error> = .success([])
    var mine: Result<[ProfileWristband], Error> = .success([])
    var delay: Duration?
    private(set) var profileCallCount = 0

    func profile(of userID: UUID) async throws -> FriendHeader? {
        profileCallCount += 1
        if let delay { try await Task.sleep(for: delay) }
        return try profile.get()
    }

    func wristbands(of userID: UUID) async throws -> [ProfileWristband] { try theirs.get() }

    func myWristbands() async throws -> [ProfileWristband] { try mine.get() }
}

@Suite("FriendProfileReader")
struct FriendProfileReaderTests {

    @Test("SupabaseFriendProfileReader with a nil client throws notConfigured from every method")
    func nilClientThrows() async {
        let reader = SupabaseFriendProfileReader(client: nil)
        await #expect(throws: FriendProfileReaderError.notConfigured) { try await reader.profile(of: UUID()) }
        await #expect(throws: FriendProfileReaderError.notConfigured) { try await reader.wristbands(of: UUID()) }
        await #expect(throws: FriendProfileReaderError.notConfigured) { try await reader.myWristbands() }
    }
}
