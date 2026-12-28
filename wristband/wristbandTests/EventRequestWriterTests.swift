//
//  EventRequestWriterTests.swift
//  wristbandTests
//
//  Protocol-conformance scaffolding for EventRequestWriter (F2-04).
//  No live Supabase calls. The nil-client path is tested here; the live
//  path is exercised manually on-device after the hosted db push.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stub conformance

/// Minimal in-process conformance used by other test suites.
final class StubEventRequestWriter: EventRequestWriter, @unchecked Sendable {

    // MARK: Recorded calls

    struct RecordedCall {
        let query: String?
    }

    private(set) var calls: [RecordedCall] = []
    var stubbedError: Error?

    // Optional delay so callers can verify isRequestingShow mid-flight.
    var sleepDuration: Duration = .zero

    // MARK: EventRequestWriter

    func create(query: String?) async throws {
        calls.append(RecordedCall(query: query))
        if sleepDuration > .zero {
            try? await Task.sleep(for: sleepDuration)
        }
        if let error = stubbedError { throw error }
    }
}

// MARK: - Suite

@Suite("EventRequestWriter")
struct EventRequestWriterTests {

    @Test("SupabaseEventRequestWriter with nil client throws notConfigured")
    func nilClientThrowsNotConfigured() async {
        let writer = SupabaseEventRequestWriter(client: nil)
        await #expect(throws: EventRequestWriterError.notConfigured) {
            try await writer.create(query: "test")
        }
    }
}
