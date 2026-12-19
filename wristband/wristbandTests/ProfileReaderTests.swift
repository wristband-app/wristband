//
//  ProfileReaderTests.swift
//  wristbandTests
//
//  F5-01: ProfileReader seam. `StubProfileReader` is shared with the view model tests.
//

import Testing
import Foundation
@testable import wristband

/// In-process `ProfileReader`. Settable results and errors, with call counters.
final class StubProfileReader: ProfileReader, @unchecked Sendable {
    struct StubError: Error {}

    var header: Result<ProfileHeader, Error> = .success(ProfileFixtures.header)
    var wristbands: Result<[ProfileWristband], Error> = .success([])
    var counts: Result<FollowCounts, Error> = .success(FollowCounts(followers: 86, following: 64))
    var delay: Duration?
    private(set) var wristbandsCallCount = 0

    func myProfile() async throws -> ProfileHeader {
        try header.get()
    }

    func myWristbands() async throws -> [ProfileWristband] {
        wristbandsCallCount += 1
        if let delay { try await Task.sleep(for: delay) }
        return try wristbands.get()
    }

    func myFollowCounts() async throws -> FollowCounts {
        try counts.get()
    }
}

@Suite("ProfileReader")
struct ProfileReaderTests {

    @Test("Embedded profile events decode missing, null, known and future categories")
    func profileEventCategories() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let cases: [(String, EventCategory?)] = [
            ("", nil), (#","category":null"#, nil), (#","category":"other""#, nil),
            (#","category":"concert""#, .concert), (#","category":"festival""#, .festival)
        ]
        for (field, expected) in cases {
            let json = """
            {"id":"1458db86-ea79-45d5-b916-cddec70d690a","name":"Show","venue_name":"Hall",
             "starts_at":"2026-06-01T12:00:00Z","year":2026,"source":"test","source_id":"1"\(field)}
            """
            let row = try decoder.decode(ProfileEventRow.self, from: Data(json.utf8))
            #expect(row.event.name == "Show")
            #expect(row.category == expected)
        }
    }

    @Test("SupabaseProfileReader with a nil client throws notConfigured from every method")
    func nilClientThrows() async {
        let reader = SupabaseProfileReader(client: nil)
        await #expect(throws: ProfileReaderError.notConfigured) { try await reader.myProfile() }
        await #expect(throws: ProfileReaderError.notConfigured) { try await reader.myWristbands() }
        await #expect(throws: ProfileReaderError.notConfigured) { try await reader.myFollowCounts() }
    }
}
