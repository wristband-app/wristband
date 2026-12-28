//
//  UserWristbandReaderTests.swift
//  wristbandTests
//
//  Protocol-conformance scaffolding for UserWristbandReader (F4-02).
//  No live Supabase calls. Mirrors the WristbandsReader test structure.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stub conformance

/// Minimal in-process `UserWristbandReader` used by other test suites.
final class StubUserWristbandReader: UserWristbandReader, @unchecked Sendable {

    var stubbedResult: ExistingWristband?
    var stubbedError: Error?
    private(set) var queriedEventIDs: [UUID] = []

    func myWristband(for eventID: UUID) async throws -> ExistingWristband? {
        queriedEventIDs.append(eventID)
        if let error = stubbedError { throw error }
        return stubbedResult
    }
}

// MARK: - Suite

@Suite("UserWristbandReader")
struct UserWristbandReaderTests {

    @Test("SupabaseUserWristbandReader with nil client throws notConfigured")
    func nilClientThrowsNotConfigured() async {
        let reader = SupabaseUserWristbandReader(client: nil)
        await #expect(throws: UserWristbandReaderError.notConfigured) {
            try await reader.myWristband(for: UUID())
        }
    }
}
