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

    @Test("StubEventRequestWriter records the call with the given query")
    func stubRecordsCall() async throws {
        let stub = StubEventRequestWriter()
        try await stub.create(query: "night fever")
        #expect(stub.calls.count == 1)
        #expect(stub.calls.first?.query == "night fever")
    }

    @Test("StubEventRequestWriter records a nil-query call (CantFindCard path)")
    func stubRecordsNilQuery() async throws {
        let stub = StubEventRequestWriter()
        try await stub.create(query: nil)
        #expect(stub.calls.count == 1)
        #expect(stub.calls.first?.query == nil)
    }

    @Test("StubEventRequestWriter propagates stubbedError")
    func stubPropagatesError() async {
        struct TestError: Error {}
        let stub = StubEventRequestWriter()
        stub.stubbedError = TestError()
        await #expect(throws: TestError.self) {
            try await stub.create(query: "test")
        }
    }
}
