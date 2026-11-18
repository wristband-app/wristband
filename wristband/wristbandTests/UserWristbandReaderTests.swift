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

    @Test("StubUserWristbandReader returns nil when no result is stubbed")
    func stubReturnsNilByDefault() async throws {
        let stub = StubUserWristbandReader()
        let result = try await stub.myWristband(for: UUID())
        #expect(result == nil)
    }

    @Test("StubUserWristbandReader returns the stubbed wristband")
    func stubReturnsStubbedWristband() async throws {
        let stub = StubUserWristbandReader()
        stub.stubbedResult = ExistingWristband(score: 8, note: "Great night", visibility: "friends", serial: 42)
        let eventID = UUID()
        let result = try await stub.myWristband(for: eventID)

        #expect(result?.score == 8)
        #expect(result?.note == "Great night")
        #expect(result?.visibility == "friends")
        #expect(result?.serial == 42)
        #expect(stub.queriedEventIDs == [eventID])
    }

    @Test("StubUserWristbandReader propagates stubbedError")
    func stubPropagatesError() async {
        struct TestError: Error {}
        let stub = StubUserWristbandReader()
        stub.stubbedError = TestError()
        await #expect(throws: TestError.self) {
            try await stub.myWristband(for: UUID())
        }
    }

    @Test("StubUserWristbandReader records each queried event ID")
    func stubRecordsQueriedEventIDs() async throws {
        let stub = StubUserWristbandReader()
        let id1 = UUID()
        let id2 = UUID()
        _ = try await stub.myWristband(for: id1)
        _ = try await stub.myWristband(for: id2)
        #expect(stub.queriedEventIDs == [id1, id2])
    }
}
