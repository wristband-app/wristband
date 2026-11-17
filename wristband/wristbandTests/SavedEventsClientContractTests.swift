//
//  SavedEventsClientContractTests.swift
//  wristbandTests
//
//  Contract tests for SavedEventsClient (F3-01).
//  Verifies protocol-level behaviour using an in-memory stub conformance.
//  No network calls; no Supabase SDK import.
//

import Testing
import Foundation
@testable import wristband

// MARK: - In-memory stub

/// An in-memory SavedEventsClient for contract verification.
private final class InMemorySavedEventsClient: SavedEventsClient, @unchecked Sendable {

    private var saved: Set<UUID> = []
    private(set) var isSavedCallCount = 0
    private(set) var setSavedCalls: [(eventID: UUID, saved: Bool)] = []

    func isSaved(eventID: UUID) async throws -> Bool {
        isSavedCallCount += 1
        return saved.contains(eventID)
    }

    func setSaved(eventID: UUID, saved: Bool) async throws {
        setSavedCalls.append((eventID, saved))
        if saved {
            self.saved.insert(eventID)
        } else {
            self.saved.remove(eventID)
        }
    }
}

// MARK: - Tests

private let testEventID = UUID(uuidString: "CCCCCCCC-0000-0000-0000-000000000001")!

@Suite("SavedEventsClient contract")
struct SavedEventsClientContractTests {

    @Test("isSaved returns false for an event that has not been saved")
    func isSavedReturnsFalseInitially() async throws {
        let client = InMemorySavedEventsClient()
        let result = try await client.isSaved(eventID: testEventID)
        #expect(result == false)
    }

    @Test("setSaved(true) then isSaved returns true")
    func setSavedTruePersists() async throws {
        let client = InMemorySavedEventsClient()
        try await client.setSaved(eventID: testEventID, saved: true)
        let result = try await client.isSaved(eventID: testEventID)
        #expect(result == true)
    }

    @Test("setSaved(false) removes the saved state")
    func setSavedFalseRemoves() async throws {
        let client = InMemorySavedEventsClient()
        try await client.setSaved(eventID: testEventID, saved: true)
        try await client.setSaved(eventID: testEventID, saved: false)
        let result = try await client.isSaved(eventID: testEventID)
        #expect(result == false)
    }

    @Test("setSaved(true) is idempotent — a second save does not error")
    func setSavedTrueIdempotent() async throws {
        let client = InMemorySavedEventsClient()
        try await client.setSaved(eventID: testEventID, saved: true)
        try await client.setSaved(eventID: testEventID, saved: true) // Should not throw
        let result = try await client.isSaved(eventID: testEventID)
        #expect(result == true)
    }

    @Test("setSaved(false) on a row that does not exist does not error")
    func setSavedFalseOnMissingRowIsNoOp() async throws {
        let client = InMemorySavedEventsClient()
        // No prior save — delete should be a no-op.
        try await client.setSaved(eventID: testEventID, saved: false) // Should not throw
        let result = try await client.isSaved(eventID: testEventID)
        #expect(result == false)
    }

    @Test("isSaved does not affect another event's saved state")
    func isSavedIsolatedPerEvent() async throws {
        let otherEventID = UUID(uuidString: "DDDDDDDD-0000-0000-0000-000000000002")!
        let client = InMemorySavedEventsClient()
        try await client.setSaved(eventID: testEventID, saved: true)

        let otherResult = try await client.isSaved(eventID: otherEventID)
        #expect(otherResult == false)
    }
}
